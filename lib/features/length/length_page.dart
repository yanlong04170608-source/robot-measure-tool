import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/models/measurement_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/engineering_math.dart';
import '../../state/app_controller.dart';
import '../../widgets/calibration_dialogs.dart';
import 'ar_measure_view.dart';
import 'length_painters.dart';

/// 模块一：长度测量页面
/// 完整实现：
/// 1. 屏幕精密双游标卡尺（银行卡 DPI 校准、mm/cm 切换）；
/// 2. 暗光管道拍照参照比例尺（补光灯常亮、定格画面、拖拽蓝/橙端点解算管径）；
/// 3. AR 实景空间测距（首版集成 ARKit/ARCore 检测与多点折线打点）；
/// 4. 机器人工程换算抽屉（弯轨曲率半径 R 过弯评估 + 编码器计米误差核算）。
class LengthPage extends StatefulWidget {
  final AppController controller;

  const LengthPage({super.key, required this.controller});

  @override
  State<LengthPage> createState() => _LengthPageState();
}

class _LengthPageState extends State<LengthPage> {
  // 游标卡尺拖拽坐标
  double _caliperY1 = 42.0;
  double _caliperY2 = 220.0;
  bool _caliperUseCm = false;
  String? _draggingJaw;

  // 拍照比例尺状态
  CameraController? _photoCam;
  bool _photoCamLoading = false;
  String? _photoCamError;
  bool _torchOn = false;
  Uint8List? _capturedPipePhoto;
  final TextEditingController _refMmCtrl = TextEditingController(text: '100');
  Offset _refA = const Offset(68, 220);
  Offset _refB = const Offset(145, 220);
  Offset _tgtA = const Offset(56, 136);
  Offset _tgtB = const Offset(278, 136);
  String? _draggingScaleHandle;

  // 弯轨半径与计米误差输入框
  final TextEditingController _chordCtrl = TextEditingController(text: '1000');
  final TextEditingController _sagittaCtrl = TextEditingController(text: '120');
  final TextEditingController _minRCtrl = TextEditingController(text: '800');
  final TextEditingController _realDistCtrl = TextEditingController(text: '10.00');
  final TextEditingController _robotDistCtrl = TextEditingController(text: '10.08');

  Future<void> _disposePhotoCamera() async {
    if (widget.controller.activeCameraGrabber != null) {
      widget.controller.activeCameraGrabber = null;
    }
    final c = _photoCam;
    _photoCam = null;
    _torchOn = false;
    await c?.dispose();
  }

  @override
  void dispose() {
    _disposePhotoCamera();
    _refMmCtrl.dispose();
    _chordCtrl.dispose();
    _sagittaCtrl.dispose();
    _minRCtrl.dispose();
    _realDistCtrl.dispose();
    _robotDistCtrl.dispose();
    super.dispose();
  }

  Future<void> _ensurePhotoCameraReady() async {
    if (_photoCam != null || _photoCamLoading) return;
    setState(() {
      _photoCamLoading = true;
      _photoCamError = null;
    });
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) setState(() => _photoCamError = '未授予相机权限');
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _photoCamError = '未检测到可用摄像头');
        return;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final cam = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      setState(() => _photoCam = cam);
      widget.controller.activeCameraGrabber = () async {
        if (_capturedPipePhoto != null) return _capturedPipePhoto;
        if (_photoCam == null || !_photoCam!.value.isInitialized) return null;
        final x = await _photoCam!.takePicture();
        return x.readAsBytes();
      };
    } catch (e) {
      if (mounted) setState(() => _photoCamError = '相机启动失败：$e');
    } finally {
      if (mounted) setState(() => _photoCamLoading = false);
    }
  }

  Future<void> _toggleTorch() async {
    if (_photoCam == null || !_photoCam!.value.isInitialized) return;
    try {
      final next = !_torchOn;
      await _photoCam!.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = next);
    } catch (_) {}
  }

  Future<void> _toggleFreezePhoto() async {
    if (_capturedPipePhoto != null) {
      setState(() => _capturedPipePhoto = null);
      return;
    }
    if (_photoCam != null && _photoCam!.value.isInitialized) {
      try {
        final file = await _photoCam!.takePicture();
        final bytes = await file.readAsBytes();
        if (mounted) setState(() => _capturedPipePhoto = bytes);
      } catch (_) {}
    }
  }

  double _computePhotoScaleTargetMm() {
    final refMm = double.tryParse(_refMmCtrl.text.trim()) ?? 100.0;
    final refPx = (_refB - _refA).distance;
    final tgtPx = (_tgtB - _tgtA).distance;
    if (refPx < 1.0) return 0.0;
    return (tgtPx / refPx) * refMm;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final isLengthTabActive = ctrl.currentTab == MainModuleTab.length;
    final needPhotoCamera = isLengthTabActive && ctrl.lengthSubMode == LengthSubMode.photoScale;

    // 帧后回调安全管理相机生命周期，避免 build 期间同步 setState 与多模块抢占摄像头
    if (needPhotoCamera && _photoCam == null && !_photoCamLoading && _photoCamError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensurePhotoCameraReady();
      });
    } else if (!needPhotoCamera && _photoCam != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _disposePhotoCamera();
      });
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 4 子模式分段导航条
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              _buildSubTab(
                context,
                label: '游标卡尺',
                active: ctrl.lengthSubMode == LengthSubMode.caliper,
                onTap: () => ctrl.setLengthSubMode(LengthSubMode.caliper),
              ),
              _buildSubTab(
                context,
                label: '拍照比例',
                active: ctrl.lengthSubMode == LengthSubMode.photoScale,
                onTap: () => ctrl.setLengthSubMode(LengthSubMode.photoScale),
              ),
              _buildSubTab(
                context,
                label: 'AR测距',
                active: ctrl.lengthSubMode == LengthSubMode.arMeasure,
                onTap: () => ctrl.setLengthSubMode(LengthSubMode.arMeasure),
              ),
              _buildSubTab(
                context,
                label: '弯轨/计米',
                active: ctrl.lengthSubMode == LengthSubMode.calculator,
                onTap: () => ctrl.setLengthSubMode(LengthSubMode.calculator),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        switch (ctrl.lengthSubMode) {
          LengthSubMode.caliper => _buildCaliperView(context),
          LengthSubMode.photoScale => _buildPhotoScaleView(context),
          LengthSubMode.arMeasure => isLengthTabActive
              ? ArMeasureView(controller: ctrl)
              : const SizedBox.shrink(),
          LengthSubMode.calculator => _buildCalculatorView(context),
        },
      ],
    );
  }

  /// 子模式 ①：屏幕精密双游标卡尺
  Widget _buildCaliperView(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final pxPerMm = ctrl.calibration.logicalPxPerMm;
    final mmVal = (_caliperY2 - _caliperY1).abs() / pxPerMm;
    final displayText = _caliperUseCm ? (mmVal / 10.0).toStringAsFixed(2) : mmVal.toStringAsFixed(1);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('屏幕精密游标夹取长度', style: TextStyle(color: p.textMuted, fontSize: 12)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        displayText,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _caliperUseCm ? 'cm' : 'mm',
                        style: TextStyle(color: p.textMuted, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: p.surfaceElevated,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    onPressed: () {
                      setState(() => _caliperUseCm = !_caliperUseCm);
                      ctrl.updateCaliperReading(mm: mmVal, useCm: _caliperUseCm);
                    },
                    child: Text(_caliperUseCm ? '切换 mm' : '切换 cm', style: TextStyle(color: p.textPrimary, fontSize: 12)),
                  ),
                  Text('DPI ${pxPerMm.toStringAsFixed(2)} px/mm', style: TextStyle(color: p.textMuted, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 295,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: p.border),
              borderRadius: BorderRadius.circular(16),
            ),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                return GestureDetector(
                  onVerticalDragStart: (d) {
                    final y = d.localPosition.dy;
                    _draggingJaw = (y - _caliperY1).abs() < (y - _caliperY2).abs() ? 'y1' : 'y2';
                  },
                  onVerticalDragUpdate: (d) {
                    final y = d.localPosition.dy.clamp(14.0, constraints.maxHeight - 14.0);
                    setState(() {
                      if (_draggingJaw == 'y1') _caliperY1 = y;
                      if (_draggingJaw == 'y2') _caliperY2 = y;
                    });
                    final nextMm = (_caliperY2 - _caliperY1).abs() / pxPerMm;
                    ctrl.updateCaliperReading(mm: nextMm, useCm: _caliperUseCm);
                  },
                  onVerticalDragEnd: (_) => _draggingJaw = null,
                  child: CustomPaint(
                    painter: VernierCaliperPainter(
                      y1: _caliperY1,
                      y2: _caliperY2,
                      logicalPxPerMm: pxPerMm,
                      useCm: _caliperUseCm,
                      palette: p,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: p.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  setState(() => _caliperY1 = 14.0);
                  ctrl.updateCaliperReading(mm: (_caliperY2 - _caliperY1).abs() / pxPerMm, useCm: _caliperUseCm);
                },
                child: Text('基准线归 0', style: TextStyle(color: p.textPrimary)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.accentSoft,
                  side: BorderSide(color: p.accent),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => showCalibrationDialog(context, ctrl),
                child: Text('银行卡 DPI 校准', style: TextStyle(color: p.accent, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 子模式 ②：暗光管道拍照参照比例尺
  Widget _buildPhotoScaleView(BuildContext context) {
    final p = context.palette;
    final refMm = double.tryParse(_refMmCtrl.text.trim()) ?? 100.0;
    final targetMm = _computePhotoScaleTargetMm();

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('按参照物推算目标尺寸', style: TextStyle(color: p.textMuted, fontSize: 12)),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          targetMm.toStringAsFixed(1),
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('mm', style: TextStyle(color: p.textMuted, fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 108,
                child: TextField(
                  controller: _refMmCtrl,
                  onChanged: (_) {
                    setState(() {});
                    widget.controller.updatePhotoScaleReading(
                      targetMm: _computePhotoScaleTargetMm(),
                      refMm: double.tryParse(_refMmCtrl.text.trim()) ?? 100.0,
                    );
                  },
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: InputDecoration(
                    labelText: '已知参照(mm)',
                    isDense: true,
                    filled: true,
                    fillColor: p.surfaceElevated,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 295,
            width: double.infinity,
            color: const Color(0xFF06090E),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                return GestureDetector(
                  onPanStart: (d) {
                    final pos = d.localPosition;
                    final map = {'rA': _refA, 'rB': _refB, 'tA': _tgtA, 'tB': _tgtB};
                    String? best;
                    double minD = 32;
                    for (final e in map.entries) {
                      final dist = (pos - e.value).distance;
                      if (dist < minD) {
                        minD = dist;
                        best = e.key;
                      }
                    }
                    _draggingScaleHandle = best;
                  },
                  onPanUpdate: (d) {
                    if (_draggingScaleHandle == null) return;
                    final pos = Offset(
                      d.localPosition.dx.clamp(12.0, constraints.maxWidth - 12.0),
                      d.localPosition.dy.clamp(12.0, constraints.maxHeight - 12.0),
                    );
                    setState(() {
                      if (_draggingScaleHandle == 'rA') _refA = pos;
                      if (_draggingScaleHandle == 'rB') _refB = pos;
                      if (_draggingScaleHandle == 'tA') _tgtA = pos;
                      if (_draggingScaleHandle == 'tB') _tgtB = pos;
                    });
                    widget.controller.updatePhotoScaleReading(
                      targetMm: _computePhotoScaleTargetMm(),
                      refMm: refMm,
                    );
                  },
                  onPanEnd: (_) => _draggingScaleHandle = null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_capturedPipePhoto != null)
                        Image.memory(_capturedPipePhoto!, fit: BoxFit.cover)
                      else if (_photoCam != null && _photoCam!.value.isInitialized)
                        CameraPreview(_photoCam!)
                      else
                        Center(
                          child: Text(
                            _photoCamError ?? (_photoCamLoading ? '正在开启相机...' : '等待相机就绪'),
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                          ),
                        ),
                      CustomPaint(
                        painter: PhotoScaleOverlayPainter(
                          refA: _refA,
                          refB: _refB,
                          tgtA: _tgtA,
                          tgtB: _tgtB,
                          refMm: refMm,
                          targetMm: targetMm,
                        ),
                      ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Row(
                          children: [
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xB3000000),
                                foregroundColor: _torchOn ? p.amber : Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                              onPressed: _toggleTorch,
                              icon: Icon(_torchOn ? Icons.flashlight_on : Icons.flashlight_off, size: 15),
                              label: Text(_torchOn ? '补光:开' : '补光:关', style: const TextStyle(fontSize: 12)),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xB3000000),
                                foregroundColor: _capturedPipePhoto != null ? p.accent : Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                              onPressed: _toggleFreezePhoto,
                              icon: Icon(_capturedPipePhoto != null ? Icons.refresh : Icons.camera, size: 15),
                              label: Text(_capturedPipePhoto != null ? '重新取景' : '定格测量', style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// 子模式 ④：弯轨曲率半径速算 & 编码器计米误差核算
  Widget _buildCalculatorView(BuildContext context) {
    final p = context.palette;
    final chord = double.tryParse(_chordCtrl.text.trim()) ?? 0;
    final sagitta = double.tryParse(_sagittaCtrl.text.trim()) ?? 0;
    final minR = double.tryParse(_minRCtrl.text.trim()) ?? 0;
    final radiusMm = EngineeringMath.calcCurveRadiusMm(chordMm: chord, sagittaMm: sagitta);
    final curvePass = radiusMm != null && radiusMm >= minR;

    final realDist = double.tryParse(_realDistCtrl.text.trim()) ?? 0;
    final robotDist = double.tryParse(_robotDistCtrl.text.trim()) ?? 0;
    final odomErr = EngineeringMath.calcOdometerErrorPercent(
      realDistanceM: realDist,
      robotDistanceM: robotDist,
    );
    final odomPass = odomErr != null && odomErr.abs() <= 1.0;

    return Column(
      children: [
        // 卡片 1：弯轨曲率半径评估
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('弯轨曲率半径速算（过弯评估）', style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                  if (radiusMm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: curvePass ? p.passBg : p.failBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        curvePass ? '可过弯 PASS' : '卡阻风险 FAIL',
                        style: TextStyle(color: curvePass ? p.passText : p.failText, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _buildNumInput(context, label: '弦长 L(mm)', ctrl: _chordCtrl, onChanged: _onCalcChanged),
                  const SizedBox(width: 8),
                  _buildNumInput(context, label: '拱高 h(mm)', ctrl: _sagittaCtrl, onChanged: _onCalcChanged),
                  const SizedBox(width: 8),
                  _buildNumInput(context, label: '最小R限(mm)', ctrl: _minRCtrl, onChanged: _onCalcChanged),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: p.border, height: 1),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('公式：R = L²/(8h) + h/2', style: TextStyle(color: p.textMuted, fontSize: 12)),
                  Text(
                    radiusMm == null ? '--' : 'R ${radiusMm.round()} mm',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 卡片 2：编码器计米误差核算
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('编码器计米误差校核', style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                  if (odomErr != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: odomPass ? p.passBg : p.failBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        odomPass ? 'PASS' : 'FAIL',
                        style: TextStyle(color: odomPass ? p.passText : p.failText, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _buildNumInput(context, label: '实际基准距离 (m)', ctrl: _realDistCtrl, onChanged: _onCalcChanged),
                  const SizedBox(width: 10),
                  _buildNumInput(context, label: '机器人计米值 (m)', ctrl: _robotDistCtrl, onChanged: _onCalcChanged),
                ],
              ),
              const SizedBox(height: 12),
              Divider(color: p.border, height: 1),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('计米相对误差（参考 ≤ ±1.0%）', style: TextStyle(color: p.textMuted, fontSize: 12)),
                  Text(
                    odomErr == null ? '--' : '${EngineeringMath.formatSigned(odomErr, decimals: 2)}%',
                    style: TextStyle(
                      color: odomPass ? p.accent : p.failText,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _onCalcChanged() {
    setState(() {});
    final chord = double.tryParse(_chordCtrl.text.trim()) ?? 0;
    final sagitta = double.tryParse(_sagittaCtrl.text.trim()) ?? 0;
    widget.controller.updateCalcCurveRadius(
      EngineeringMath.calcCurveRadiusMm(chordMm: chord, sagittaMm: sagitta),
    );
  }

  Widget _buildNumInput(
    BuildContext context, {
    required String label,
    required TextEditingController ctrl,
    required VoidCallback onChanged,
  }) {
    final p = context.palette;
    return Expanded(
      child: TextField(
        controller: ctrl,
        onChanged: (_) => onChanged(),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(
          color: p.textPrimary,
          fontSize: 13,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          filled: true,
          fillColor: p.surfaceElevated,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }

  Widget _buildSubTab(
    BuildContext context, {
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? p.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? p.accent : p.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
