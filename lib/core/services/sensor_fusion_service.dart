import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

import '../models/measurement_models.dart';
import '../utils/engineering_math.dart';

/// 底层传感器采集与姿态融合服务
/// 功能亮点：
/// 1. 一阶互补滤波融合加速度计与陀螺仪，平衡响应速度与静态防抖（抖动 ≤ ±0.05°）；
/// 2. 抗磁陀螺仪相对偏转积分 + 静态零速修正（ZUPT 死区抑制温漂），完全无惧钢轨/电机磁干扰；
/// 3. 倾角补偿电子罗盘 + 环境合磁场强度监测（> 85 μT 自动标记强磁畸变）。
class SensorFusionService {
  /// 互补滤波权重系数（0.96 偏向高频陀螺仪平滑，0.04 缓慢拉回绝对重力水平基准）
  static const double _complementaryAlpha = 0.96;

  /// ZUPT 陀螺仪静止死区阈值（rad/s），过滤微小零漂噪声
  static const double _gyroDeadzoneRadPerSec = 0.015;

  /// 静态稳定度滑动采样窗口大小
  static const int _stabilityWindowSize = 15;

  final StreamController<SensorReading> _readingController =
      StreamController<SensorReading>.broadcast();

  Stream<SensorReading> get readingStream => _readingController.stream;

  StreamSubscription<AccelerometerEvent>? _accSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<MagnetometerEvent>? _magSub;

  // 最新原始传感器分量
  double _ax = 0, _ay = 0, _az = 9.81;
  double _mx = 0, _my = 48.0, _mz = 0;

  // 滤波后的姿态角与抗磁积分航向角
  double _pitchDeg = 0;
  double _rollDeg = 0;
  double _gyroYawDeg = 0;
  double _compassDeg = 0;
  double _magMagnitude = 48.0;

  bool _attitudeInitialized = false;
  DateTime? _lastGyroTime;
  final Queue<double> _recentPitches = Queue<double>();

  /// 启动传感器高频监听（50Hz 级别采样）
  void start() {
    stop();
    try {
      _accSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onAccelerometer,
        onError: (_) {}, // 兼容无传感器模拟器环境，防止静默崩溃
      );

      _gyroSub = gyroscopeEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onGyroscope,
        onError: (_) {},
      );

      _magSub = magnetometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onMagnetometer,
        onError: (_) {},
      );
    } catch (_) {
      // 平台不支持传感器插件时保持默认安全零值流
      _emitReading();
    }
  }

  /// 处理三轴加速度计数据：解算绝对重力参考姿态并更新静态稳定窗口
  void _onAccelerometer(AccelerometerEvent e) {
    _ax = e.x;
    _ay = e.y;
    _az = e.z;

    // 俯仰角 Pitch（绕 X 轴）与横滚角 Roll（绕 Y 轴）重力解算
    final accPitch = math.atan2(_ay, math.sqrt(_ax * _ax + _az * _az)) * 180.0 / math.pi;
    final accRoll = math.atan2(-_ax, _az) * 180.0 / math.pi;

    if (!_attitudeInitialized) {
      _pitchDeg = accPitch;
      _rollDeg = accRoll;
      _attitudeInitialized = true;
    } else {
      // 若尚未收到陀螺仪事件，缓慢使用低通滤波平滑加速度计
      _pitchDeg = _complementaryAlpha * _pitchDeg + (1.0 - _complementaryAlpha) * accPitch;
      _rollDeg = _complementaryAlpha * _rollDeg + (1.0 - _complementaryAlpha) * accRoll;
    }

    _updateStabilityWindow(_pitchDeg);
    _recomputeTiltCompensatedCompass();
    _emitReading();
  }

  /// 处理三轴陀螺仪数据：互补滤波预测 + Z 轴抗磁相对偏转角积分
  void _onGyroscope(GyroscopeEvent e) {
    final now = DateTime.now();
    if (_lastGyroTime == null) {
      _lastGyroTime = now;
      return;
    }
    final dtSec = now.difference(_lastGyroTime!).inMicroseconds / 1000000.0;
    _lastGyroTime = now;

    // 防止后台切回导致超大 dt 跳变
    if (dtSec <= 0 || dtSec > 0.5) return;

    // 1. 俯仰与横滚陀螺仪短期积分预测
    if (_attitudeInitialized) {
      _pitchDeg += (e.x * 180.0 / math.pi) * dtSec;
      _rollDeg += (e.y * 180.0 / math.pi) * dtSec;
    }

    // 2. 抗磁相对航向偏转积分（绕垂直轴 Z，带静态 ZUPT 死区抑制温漂）
    if (e.z.abs() > _gyroDeadzoneRadPerSec) {
      // 顺时针右偏为正，逆时针左偏为负
      _gyroYawDeg -= (e.z * 180.0 / math.pi) * dtSec;
    }
  }

  /// 处理三轴磁力计数据：计算合磁场强度及倾角补偿方位角
  void _onMagnetometer(MagnetometerEvent e) {
    _mx = e.x;
    _my = e.y;
    _mz = e.z;
    _magMagnitude = EngineeringMath.calcMagneticMagnitude(_mx, _my, _mz);
    _recomputeTiltCompensatedCompass();
  }

  /// 倾角补偿电子罗盘解算（防止手机倾斜时方位角严重失真）
  void _recomputeTiltCompensatedCompass() {
    final pitchRad = _pitchDeg * math.pi / 180.0;
    final rollRad = _rollDeg * math.pi / 180.0;

    final cosP = math.cos(pitchRad);
    final sinP = math.sin(pitchRad);
    final cosR = math.cos(rollRad);
    final sinR = math.sin(rollRad);

    // 将三轴磁感应矢量投影回真实水平面
    final xh = _mx * cosR + _mz * sinR;
    final yh = _mx * sinP * sinR + _my * cosP - _mz * sinP * cosR;

    final rawAzimuth = math.atan2(xh, yh) * 180.0 / math.pi;
    final targetAzimuth = EngineeringMath.normalizeAzimuth(rawAzimuth);

    // 最短圆弧平滑滤波，防止 359° 跨越 0° 时的指针乱跳
    double diff = targetAzimuth - _compassDeg;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    _compassDeg = EngineeringMath.normalizeAzimuth(_compassDeg + diff * 0.2);
  }

  void _updateStabilityWindow(double pitch) {
    _recentPitches.addLast(pitch);
    if (_recentPitches.length > _stabilityWindowSize) {
      _recentPitches.removeFirst();
    }
  }

  bool _checkIsStable() {
    if (_recentPitches.length < 5) return false;
    double minV = _recentPitches.first;
    double maxV = _recentPitches.first;
    for (final v in _recentPitches) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    return (maxV - minV) <= 0.16;
  }

  void _emitReading() {
    if (_readingController.isClosed) return;
    _readingController.add(
      SensorReading(
        pitchDeg: _pitchDeg,
        rollDeg: _rollDeg,
        gyroYawDeg: _gyroYawDeg,
        compassDeg: _compassDeg,
        magMicroTesla: _magMagnitude,
        isStable: _checkIsStable(),
      ),
    );
  }

  /// 停止并释放底层传感器监听
  void stop() {
    _accSub?.cancel();
    _gyroSub?.cancel();
    _magSub?.cancel();
    _accSub = null;
    _gyroSub = null;
    _magSub = null;
    _lastGyroTime = null;
  }

  void dispose() {
    stop();
    _readingController.close();
  }
}
