import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/models/measurement_models.dart';
import '../core/services/calibration_storage_service.dart';
import '../core/services/sensor_fusion_service.dart';
import '../core/services/volume_key_service.dart';
import '../core/services/watermark_photo_service.dart';
import '../core/utils/engineering_math.dart';

/// 全局应用状态控制器
/// 职责：统一驱动传感器读数、HOLD 盲操锁定、公差判定、峰值保持 Peak Hold、
/// 相对归零 Tare、校准持久化以及水印照片保存相册
class AppController extends ChangeNotifier {
  final SensorFusionService _sensorService;
  final CalibrationStorageService _calibrationStorage;
  final VolumeKeyService _volumeKeyService;
  final WatermarkPhotoService _watermarkService;

  StreamSubscription<SensorReading>? _sensorSub;

  /// 外界当前页面注册的可选“现场相机底图抓拍器”（如实景量角、拍照比例尺或 AR 页）
  Future<Uint8List?> Function()? activeCameraGrabber;

  AppController({
    SensorFusionService? sensorService,
    CalibrationStorageService? calibrationStorage,
    VolumeKeyService? volumeKeyService,
    WatermarkPhotoService? watermarkService,
  })  : _sensorService = sensorService ?? SensorFusionService(),
        _calibrationStorage = calibrationStorage ?? CalibrationStorageService(),
        _volumeKeyService = volumeKeyService ?? VolumeKeyService(),
        _watermarkService = watermarkService ?? WatermarkPhotoService();

  // ---- 主题与导航状态 ----
  bool _isDarkMode = true; // 默认地下管廊暗光高对比主题
  MainModuleTab _currentTab = MainModuleTab.slope;
  LengthSubMode _lengthSubMode = LengthSubMode.caliper;
  AngleSubMode _angleSubMode = AngleSubMode.gyroAntiMag;
  SlopeSubMode _slopeSubMode = SlopeSubMode.singleAxis;
  SlopeUnit _slopeUnit = SlopeUnit.degree;

  // ---- 传感器、锁定与基准状态 ----
  SensorReading _rawReading = SensorReading.zero;
  bool _isHold = false;
  SensorReading? _holdReading;

  CalibrationParams _calibration = const CalibrationParams();
  double _slopeTarePitchDeg = 0.0;
  double _slopeTareRollDeg = 0.0;
  double _gyroZeroYawDeg = 0.0;
  bool _gyroMultiTurn = false;

  // ---- 峰值保持（Peak Hold） ----
  bool _peakEnabled = false;
  double _peakMaxPitchDeg = 0.0;
  double _peakMaxRollDeg = 0.0;

  // ---- 公差判定配置 ----
  ToleranceConfig _toleranceConfig = const ToleranceConfig();

  // ---- 各非传感器交互子模块的实时读数缓存（供水印拍照和公差判定使用） ----
  double caliperLengthMm = 42.6;
  bool caliperUseCm = false;
  double photoScaleTargetMm = 308.5;
  double photoScaleRefMm = 100.0;
  double arTotalMeters = 0.0;
  int arSegmentCount = 0;
  double camProtractorAngleDeg = 45.0;
  double? calcCurveRadiusMm;

  // ---- 本次会话已存相册的水印照片列表与全局提示回调 ----
  final List<SavedWatermarkPhoto> _savedPhotos = [];
  bool _isCapturingWatermark = false;
  void Function(String message)? onFeedbackMessage;

  // Getters
  bool get isDarkMode => _isDarkMode;
  MainModuleTab get currentTab => _currentTab;
  LengthSubMode get lengthSubMode => _lengthSubMode;
  AngleSubMode get angleSubMode => _angleSubMode;
  SlopeSubMode get slopeSubMode => _slopeSubMode;
  SlopeUnit get slopeUnit => _slopeUnit;
  bool get isHold => _isHold;
  CalibrationParams get calibration => _calibration;
  double get slopeTarePitchDeg => _slopeTarePitchDeg;
  double get slopeTareRollDeg => _slopeTareRollDeg;
  double get gyroZeroYawDeg => _gyroZeroYawDeg;
  bool get gyroMultiTurn => _gyroMultiTurn;
  bool get peakEnabled => _peakEnabled;
  double get peakMaxPitchDeg => _peakMaxPitchDeg;
  double get peakMaxRollDeg => _peakMaxRollDeg;
  ToleranceConfig get toleranceConfig => _toleranceConfig;
  List<SavedWatermarkPhoto> get savedPhotos => List.unmodifiable(_savedPhotos);
  bool get isCapturingWatermark => _isCapturingWatermark;

  /// 获取生效中的传感器读数（已应用 HOLD 冻结 + 180° 镜头凸起零偏补偿 + Tare 相对归零）
  SensorReading get effectiveReading {
    final base = (_isHold && _holdReading != null) ? _holdReading! : _rawReading;
    return SensorReading(
      pitchDeg: base.pitchDeg - _calibration.lensPitchOffsetDeg - _slopeTarePitchDeg,
      rollDeg: base.rollDeg - _calibration.lensRollOffsetDeg - _slopeTareRollDeg,
      gyroYawDeg: EngineeringMath.normalizeRelativeYaw(
        base.gyroYawDeg - _gyroZeroYawDeg,
        multiTurn: _gyroMultiTurn,
      ),
      compassDeg: base.compassDeg,
      magMicroTesla: base.magMicroTesla,
      isStable: base.isStable,
    );
  }

  /// 获取尚未减去 Tare 归零、仅做了镜头凸起补偿的绝对重力倾角（用于 180° 校准与 Tare）
  SensorReading get rawReading => _rawReading;

  /// 是否处于强铁磁干扰环境（> 85 μT）
  bool get isMagneticInterference =>
      effectiveReading.magMicroTesla > EngineeringMath.magneticInterferenceThresholdUt;

  /// 初始化：加载离线校准参数、启动传感器融合及双端音量键盲操监听
  Future<void> initialize() async {
    _calibration = await _calibrationStorage.load();
    _sensorService.start();
    _sensorSub = _sensorService.readingStream.listen(_onSensorUpdate);
    _volumeKeyService.init(onVolumePressed: () => toggleHold(fromVolumeKey: true));
    notifyListeners();
  }

  void _onSensorUpdate(SensorReading reading) {
    _rawReading = reading;
    if (_peakEnabled && !_isHold) {
      final eff = effectiveReading;
      if (eff.pitchDeg.abs() > _peakMaxPitchDeg.abs()) {
        _peakMaxPitchDeg = eff.pitchDeg;
      }
      if (eff.rollDeg.abs() > _peakMaxRollDeg.abs()) {
        _peakMaxRollDeg = eff.rollDeg;
      }
    }
    notifyListeners();
  }

  // ---- 导航与主题切换 ----
  void toggleThemeMode() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  void setMainTab(MainModuleTab tab) {
    if (_currentTab == tab) return;
    _currentTab = tab;
    notifyListeners();
  }

  void setLengthSubMode(LengthSubMode mode) {
    _lengthSubMode = mode;
    notifyListeners();
  }

  void setAngleSubMode(AngleSubMode mode) {
    _angleSubMode = mode;
    notifyListeners();
  }

  void setSlopeSubMode(SlopeSubMode mode) {
    _slopeSubMode = mode;
    notifyListeners();
  }

  void setSlopeUnit(SlopeUnit unit) {
    _slopeUnit = unit;
    notifyListeners();
  }

  // ---- 全局盲操 HOLD 锁定 ----
  void toggleHold({bool fromVolumeKey = false}) {
    if (!_isHold) {
      _holdReading = _rawReading;
      _isHold = true;
      onFeedbackMessage?.call(fromVolumeKey ? '物理音量键盲操：读数已锁定 (HOLD)' : '当前读数已锁定 (HOLD)');
    } else {
      _isHold = false;
      _holdReading = null;
      onFeedbackMessage?.call('已解锁，恢复实时采样');
    }
    notifyListeners();
  }

  // ---- 倾斜坡度：相对归零与峰值保持 ----
  void setSlopeTareHere() {
    _slopeTarePitchDeg = _rawReading.pitchDeg - _calibration.lensPitchOffsetDeg;
    _slopeTareRollDeg = _rawReading.rollDeg - _calibration.lensRollOffsetDeg;
    onFeedbackMessage?.call('已将当前斜面设为相对 0.0° 基准');
    notifyListeners();
  }

  void clearSlopeTare() {
    _slopeTarePitchDeg = 0.0;
    _slopeTareRollDeg = 0.0;
    onFeedbackMessage?.call('已恢复绝对重力水平基准');
    notifyListeners();
  }

  void togglePeakHold() {
    _peakEnabled = !_peakEnabled;
    if (_peakEnabled) {
      final eff = effectiveReading;
      _peakMaxPitchDeg = eff.pitchDeg;
      _peakMaxRollDeg = eff.rollDeg;
    }
    notifyListeners();
  }

  void resetPeakHold() {
    final eff = effectiveReading;
    _peakMaxPitchDeg = eff.pitchDeg;
    _peakMaxRollDeg = eff.rollDeg;
    onFeedbackMessage?.call('极限峰值记录已清零');
    notifyListeners();
  }

  // ---- 偏转角度：抗磁陀螺仪基准归零与量程切换 ----
  void setGyroZeroHere() {
    _gyroZeroYawDeg = _rawReading.gyroYawDeg;
    onFeedbackMessage?.call('已将当前朝向设为 0.0° 相对基准向');
    notifyListeners();
  }

  void toggleGyroMultiTurn() {
    _gyroMultiTurn = !_gyroMultiTurn;
    notifyListeners();
  }

  /// 一键从强磁告警的指南针切换至抗磁陀螺仪并立即归零
  void switchToAntiMagneticMode() {
    _angleSubMode = AngleSubMode.gyroAntiMag;
    _gyroZeroYawDeg = _rawReading.gyroYawDeg;
    onFeedbackMessage?.call('已切换至抗磁陀螺仪模式并自动归零');
    notifyListeners();
  }

  // ---- 公差设置与校准参数持久化 ----
  void updateTolerance(ToleranceConfig config) {
    _toleranceConfig = config;
    notifyListeners();
  }

  Future<void> updateCalibration(CalibrationParams next) async {
    _calibration = next;
    await _calibrationStorage.save(next);
    notifyListeners();
  }

  // ---- 子模块交互读数回写 ----
  void updateCaliperReading({required double mm, required bool useCm}) {
    caliperLengthMm = mm;
    caliperUseCm = useCm;
    notifyListeners();
  }

  void updatePhotoScaleReading({required double targetMm, required double refMm}) {
    photoScaleTargetMm = targetMm;
    photoScaleRefMm = refMm;
    notifyListeners();
  }

  void updateArReading({required double totalMeters, required int segments}) {
    arTotalMeters = totalMeters;
    arSegmentCount = segments;
    notifyListeners();
  }

  void updateCamProtractorReading(double innerAngleDeg) {
    camProtractorAngleDeg = innerAngleDeg;
    notifyListeners();
  }

  void updateCalcCurveRadius(double? radiusMm) {
    calcCurveRadiusMm = radiusMm;
    notifyListeners();
  }

  /// 汇总当前激活页面的主测量快照（供公差横幅与水印快门统一消费）
  MeasurementSnapshot buildCurrentSnapshot() {
    final eff = effectiveReading;

    if (_currentTab == MainModuleTab.slope) {
      final deg = eff.pitchDeg;
      final pct = EngineeringMath.degToPercent(deg);
      final pm = EngineeringMath.degToPermille(deg);

      double numeric = deg;
      String unit = '°';
      String mainTxt = '${EngineeringMath.formatSigned(deg)}°';
      if (_slopeUnit == SlopeUnit.percent) {
        numeric = pct;
        unit = '%';
        mainTxt = '${EngineeringMath.formatSigned(pct)}%';
      } else if (_slopeUnit == SlopeUnit.permille) {
        numeric = pm;
        unit = '‰';
        mainTxt = '${EngineeringMath.formatSigned(pm)}‰';
      }

      final subTxt = _slopeSubMode == SlopeSubMode.singleAxis
          ? '${EngineeringMath.formatSigned(deg)}° | ${EngineeringMath.formatSigned(pct)}% | ${EngineeringMath.formatSigned(pm)}‰'
          : 'Pitch ${EngineeringMath.formatSigned(eff.pitchDeg)}° | Roll ${EngineeringMath.formatSigned(eff.rollDeg)}°';

      final extra = _peakEnabled
          ? '峰值捕捉: Max Pitch ${EngineeringMath.formatSigned(_peakMaxPitchDeg)}° / Roll ${_peakMaxRollDeg.abs().toStringAsFixed(1)}°'
          : (_slopeTarePitchDeg != 0
              ? '相对归零基准 (原 ${EngineeringMath.formatSigned(_slopeTarePitchDeg)}°)'
              : '绝对重力水平基准');

      return MeasurementSnapshot(
        moduleTitle: _slopeSubMode == SlopeSubMode.singleAxis ? '倾斜坡度 · 单轴侧立' : '倾斜坡度 · 双轴姿态',
        primaryText: mainTxt,
        subText: subTxt,
        extraNote: extra,
        numericValue: numeric,
        unit: unit,
      );
    }

    if (_currentTab == MainModuleTab.angle) {
      if (_angleSubMode == AngleSubMode.gyroAntiMag) {
        return MeasurementSnapshot(
          moduleTitle: '偏转角度 · 抗磁陀螺仪',
          primaryText: '${EngineeringMath.formatSigned(eff.gyroYawDeg)}°',
          subText: eff.gyroYawDeg >= 0 ? '右偏（顺时针）· 抗磁锁相' : '左偏（逆时针）· 抗磁锁相',
          extraNote: _gyroMultiTurn ? '连续多圈累计量程' : '±180° 相对偏转量程',
          numericValue: eff.gyroYawDeg,
          unit: '°',
        );
      }
      if (_angleSubMode == AngleSubMode.camProtract) {
        return MeasurementSnapshot(
          moduleTitle: '偏转角度 · 实景分划量角',
          primaryText: '${camProtractorAngleDeg.toStringAsFixed(1)}°',
          subText: '内角 ${camProtractorAngleDeg.toStringAsFixed(1)}° | 外补角 ${(180.0 - camProtractorAngleDeg).toStringAsFixed(1)}°',
          extraNote: '非接触摄像头折角测量',
          numericValue: camProtractorAngleDeg,
          unit: '°',
        );
      }
      return MeasurementSnapshot(
        moduleTitle: '偏转角度 · 地磁方位角',
        primaryText: '${eff.compassDeg.toStringAsFixed(1)}°',
        subText: '${EngineeringMath.azimuthToDirectionLabel(eff.compassDeg)} | 磁场 ${eff.magMicroTesla.round()} μT',
        extraNote: isMagneticInterference ? '警告：周边存在强铁磁干扰 (>85 μT)' : '地磁场强度正常',
        numericValue: eff.compassDeg,
        unit: '°',
      );
    }

    // 长度测量模块
    switch (_lengthSubMode) {
      case LengthSubMode.caliper:
        final val = caliperUseCm ? caliperLengthMm / 10.0 : caliperLengthMm;
        final unit = caliperUseCm ? 'cm' : 'mm';
        return MeasurementSnapshot(
          moduleTitle: '长度测量 · 屏幕游标卡尺',
          primaryText: caliperUseCm ? '${val.toStringAsFixed(2)} cm' : '${val.toStringAsFixed(1)} mm',
          subText: 'DPI 系数 ${_calibration.logicalPxPerMm.toStringAsFixed(2)} px/mm',
          extraNote: '屏幕精密双游标夹取测量',
          numericValue: val,
          unit: unit,
        );
      case LengthSubMode.photoScale:
        return MeasurementSnapshot(
          moduleTitle: '长度测量 · 拍照参照比例',
          primaryText: '${photoScaleTargetMm.toStringAsFixed(1)} mm',
          subText: '参照基准 ${photoScaleRefMm.toStringAsFixed(0)} mm',
          extraNote: '暗光管道拍照定格比例换算',
          numericValue: photoScaleTargetMm,
          unit: 'mm',
        );
      case LengthSubMode.arMeasure:
        return MeasurementSnapshot(
          moduleTitle: '长度测量 · AR 空间测距',
          primaryText: '${arTotalMeters.toStringAsFixed(2)} m',
          subText: '共 $arSegmentCount 段空间折线累计',
          extraNote: 'ARKit / ARCore 实景测距',
          numericValue: arTotalMeters,
          unit: 'm',
        );
      case LengthSubMode.calculator:
        final r = calcCurveRadiusMm ?? 0;
        return MeasurementSnapshot(
          moduleTitle: '长度测量 · 弯轨曲率速算',
          primaryText: r > 0 ? 'R ${r.round()} mm' : '--',
          subText: '弦长与拱高换算转弯半径',
          extraNote: '轨道过弯通过性评估',
          numericValue: r,
          unit: 'mm',
        );
    }
  }

  /// 当前模块公差判定结果
  ToleranceResult? get currentToleranceResult {
    final snap = buildCurrentSnapshot();
    return EngineeringMath.evaluateTolerance(
      value: snap.numericValue,
      config: _toleranceConfig,
      unit: snap.unit,
    );
  }

  /// 执行一键拍水印照并保存至手机系统相册
  Future<void> captureAndSaveWatermarkPhoto() async {
    if (_isCapturingWatermark) return;
    _isCapturingWatermark = true;
    notifyListeners();

    try {
      Uint8List? cameraBytes;
      if (activeCameraGrabber != null) {
        try {
          cameraBytes = await activeCameraGrabber!();
        } catch (_) {
          // 相机抓拍失败时回退至工业仪表快照底图，确保绝不丢失取证数据
          cameraBytes = null;
        }
      }

      final snapshot = buildCurrentSnapshot();
      final saved = await _watermarkService.captureAndSave(
        snapshot: snapshot,
        isHoldLocked: _isHold,
        toleranceResult: currentToleranceResult,
        backgroundPhotoBytes: cameraBytes,
      );
      _savedPhotos.insert(0, saved);
      onFeedbackMessage?.call('水印照片已保存至系统相册（${snapshot.primaryText}）');
    } catch (e) {
      onFeedbackMessage?.call('保存相册失败，请检查相册权限：$e');
    } finally {
      _isCapturingWatermark = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sensorSub?.cancel();
    _sensorService.dispose();
    _volumeKeyService.dispose();
    super.dispose();
  }
}
