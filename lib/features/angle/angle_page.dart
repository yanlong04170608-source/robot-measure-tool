import 'dart:typed_data';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/models/measurement_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/engineering_math.dart';
import '../../state/app_controller.dart';
import 'angle_painters.dart';

/// 模块二：偏转角度测量页面
/// 包含三大模式：
/// 1. 抗磁相对偏转（纯陀螺仪，钢轨/电机旁无磁干扰测量云台旋转角与直线跑偏角）；
/// 2. 摄像头实景分划板量角器（支持补光、冻结画面与拖拽三点测量管道弯头/道岔角度）；
/// 3. 地磁绝对方位指南针（实时检测环境合磁场强度，>85 μT 自动触发强磁熔断警告并一键切抗磁）。
class AnglePage extends StatefulWidget {
  final AppController controller;

  const AnglePage({super.key, required this.controller});

  @override
  State<AnglePage> createState() => _AnglePageState();
}

class _AnglePageState extends State<AnglePage> {
  // 实景量角器相机状态与拖拽端点
  CameraController? _camController;
  bool _camInitializing = false;
  String? _camError;
  Uint8List? _frozenPhotoBytes;

  Offset _vertex = const Offset(165, 190);
  Offset _p1 = const Offset(285, 190);
  Offset _p2 = const Offset(250, 105);
  String? _draggingHandle;

  @override
  void dispose() {
    _disposeCamera();
    super.dispose();
  }

  Future<void> _ensureCameraReady() async {
    if (_camController != null || _camInitializing) return;
    setState(() {
      _camInitializing = true;
      _camError = null;
    });
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        setState(() => _camError = '未授予相机权限，请前往系统设置开启');
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _camError = '当前设备未检测到可用摄像头');
        return;
      }
      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final cam = CameraController(rear, ResolutionPreset.medium, enableAudio: false);
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      setState(() => _camController = cam);
      // 向全局状态注册当前相机底图抓拍器，便于水印快门抓取实景底图
      widget.controller.activeCameraGrabber = () async {
        if (_frozenPhotoBytes != null) return _frozenPhotoBytes;
        if (_camController == null || !_camController!.value.isInitialized) return null;
        final xFile = await _camController!.takePicture();
        return xFile.readAsBytes();
      };
    } catch (e) {
      if (mounted) {
        setState(() => _camError = '相机初始化失败：$e');
      }
    } finally {
      if (mounted) setState(() => _camInitializing = false);
    }
  }

  Future<void> _disposeCamera() async {
    if (widget.controller.activeCameraGrabber != null) {
      widget.controller.activeCameraGrabber = null;
    }
    final c = _camController;
    _camController = null;
    await c?.dispose();
  }

  Future<void> _toggleFreezeFrame() async {
    if (_frozenPhotoBytes != null) {
      setState(() => _frozenPhotoBytes = null);
      return;
    }
    if (_camController != null && _camController!.value.isInitialized) {
      try {
        final file = await _camController!.takePicture();
        final bytes = await file.readAsBytes();
        if (mounted) setState(() => _frozenPhotoBytes = bytes);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final needCamera = ctrl.currentTab == MainModuleTab.angle &&
        ctrl.angleSubMode == AngleSubMode.camProtract;

    // 使用帧后回调安全启停摄像头，避免在 build 阶段同步调用 setState 且防止多模块抢占后置摄像头
    if (needCamera && _camController == null && !_camInitializing && _camError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureCameraReady();
      });
    } else if (!needCamera && _camController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _disposeCamera();
      });
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 三模式分段切换条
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
                label: '抗磁陀螺仪',
                active: ctrl.angleSubMode == AngleSubMode.gyroAntiMag,
                onTap: () => ctrl.setAngleSubMode(AngleSubMode.gyroAntiMag),
              ),
              _buildSubTab(
                context,
                label: '实景量角',
                active: ctrl.angleSubMode == AngleSubMode.camProtract,
                onTap: () => ctrl.setAngleSubMode(AngleSubMode.camProtract),
              ),
              _buildSubTab(
                context,
                label: '地磁方位',
                active: ctrl.angleSubMode == AngleSubMode.compass,
                onTap: () => ctrl.setAngleSubMode(AngleSubMode.compass),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (ctrl.angleSubMode == AngleSubMode.gyroAntiMag)
          _buildGyroAntiMagView(context)
        else if (ctrl.angleSubMode == AngleSubMode.camProtract)
          _buildCameraProtractorView(context)
        else
          _buildCompassView(context),
      ],
    );
  }

  /// 模式 A：抗磁相对偏转模式（纯陀螺仪积分）
  Widget _buildGyroAntiMagView(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final relYaw = ctrl.effectiveReading.gyroYawDeg;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: p.accentSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.accent.withAlpha(110)),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: p.accent, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '抗磁锁相中（屏蔽磁力计，无惧钢轨 / 铁管 / 电机干扰）',
                  style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 245,
                width: double.infinity,
                child: CustomPaint(
                  painter: AntiMagGyroPainter(relYawDeg: relYaw, palette: p),
                ),
              ),
              Divider(color: p.border, height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    relYaw.abs() < 0.2
                        ? '已对齐基准向'
                        : (relYaw > 0 ? '右偏（顺时针）' : '左偏（逆时针）'),
                    style: TextStyle(
                      color: relYaw >= 0 ? p.accent : p.amber,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '基准零点：${ctrl.gyroZeroYawDeg.toStringAsFixed(1)}°',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: const Color(0xFF0B1017),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: ctrl.setGyroZeroHere,
                child: const Text('设为 0.0° 基准向', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: p.border),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: ctrl.toggleGyroMultiTurn,
                child: Text(
                  ctrl.gyroMultiTurn ? '量程：连续多圈' : '量程：±180°',
                  style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 模式 B：摄像头实景分划板量角器
  Widget _buildCameraProtractorView(BuildContext context) {
    final p = context.palette;
    final innerDeg = EngineeringMath.calcVertexAngleDeg(
      ox: _vertex.dx,
      oy: _vertex.dy,
      ax: _p1.dx,
      ay: _p1.dy,
      bx: _p2.dx,
      by: _p2.dy,
    );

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
                  Text('实景弯头 / 轨道折角', style: TextStyle(color: p.textMuted, fontSize: 12)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${innerDeg.toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '外补角 ${(180.0 - innerDeg).toStringAsFixed(1)}°',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: _frozenPhotoBytes != null ? p.amber : p.border),
                ),
                onPressed: _toggleFreezeFrame,
                icon: Icon(
                  _frozenPhotoBytes != null ? Icons.play_arrow : Icons.pause,
                  size: 16,
                  color: _frozenPhotoBytes != null ? p.amber : p.textPrimary,
                ),
                label: Text(
                  _frozenPhotoBytes != null ? '恢复实景' : '冻结画面',
                  style: TextStyle(color: p.textPrimary, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 310,
            width: double.infinity,
            color: const Color(0xFF0A0F18),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                return GestureDetector(
                  onPanStart: (details) {
                    final pos = details.localPosition;
                    final candidates = {'O': _vertex, 'A': _p1, 'B': _p2};
                    String? best;
                    double minDist = 36;
                    for (final entry in candidates.entries) {
                      final d = (pos - entry.value).distance;
                      if (d < minDist) {
                        minDist = d;
                        best = entry.key;
                      }
                    }
                    _draggingHandle = best;
                  },
                  onPanUpdate: (details) {
                    if (_draggingHandle == null) return;
                    final pos = Offset(
                      details.localPosition.dx.clamp(16.0, constraints.maxWidth - 16.0),
                      details.localPosition.dy.clamp(16.0, constraints.maxHeight - 16.0),
                    );
                    setState(() {
                      if (_draggingHandle == 'O') _vertex = pos;
                      if (_draggingHandle == 'A') _p1 = pos;
                      if (_draggingHandle == 'B') _p2 = pos;
                    });
                    final nextDeg = EngineeringMath.calcVertexAngleDeg(
                      ox: _vertex.dx,
                      oy: _vertex.dy,
                      ax: _p1.dx,
                      ay: _p1.dy,
                      bx: _p2.dx,
                      by: _p2.dy,
                    );
                    widget.controller.updateCamProtractorReading(nextDeg);
                  },
                  onPanEnd: (_) => _draggingHandle = null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_frozenPhotoBytes != null)
                        Image.memory(_frozenPhotoBytes!, fit: BoxFit.cover)
                      else if (_camController != null && _camController!.value.isInitialized)
                        CameraPreview(_camController!)
                      else
                        Center(
                          child: Text(
                            _camError ?? (_camInitializing ? '正在启动摄像头...' : '等待相机就绪'),
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                          ),
                        ),
                      CustomPaint(
                        painter: ProtractorOverlayPainter(
                          vertex: _vertex,
                          p1: _p1,
                          p2: _p2,
                          palette: p,
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xB3000000),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '拖动 O / A / B 三个圆点对齐弯头或道岔边缘即可读出夹角',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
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

  /// 模式 C：地磁绝对方位指南针（带 >85 μT 强磁干扰熔断警告）
  Widget _buildCompassView(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final eff = ctrl.effectiveReading;
    final isWarn = ctrl.isMagneticInterference;

    return Column(
      children: [
        if (isWarn) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.failBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.failBorder, width: 1.5),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: p.failText, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '检测到强铁磁干扰（${eff.magMicroTesla.round()} μT）',
                        style: TextStyle(color: p.failText, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '靠近钢轨/电机测偏转请切抗磁陀螺仪',
                        style: TextStyle(color: p.textPrimary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: const Color(0xFF0B1017),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                  onPressed: ctrl.switchToAntiMagneticMode,
                  child: const Text('一键切抗磁', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 255,
                width: double.infinity,
                child: CustomPaint(
                  painter: CompassDialPainter(
                    azimuthDeg: eff.compassDeg,
                    isInterference: isWarn,
                    palette: p,
                  ),
                ),
              ),
              Divider(color: p.border, height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '环境合磁场：${eff.magMicroTesla.round()} μT',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    isWarn ? '强磁畸变警告' : '地磁强度正常 (25~65 μT)',
                    style: TextStyle(
                      color: isWarn ? p.failText : p.passText,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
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
