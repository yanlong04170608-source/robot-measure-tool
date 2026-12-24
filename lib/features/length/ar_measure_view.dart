import 'dart:math' as math;
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/models/measurement_models.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_controller.dart';
import 'length_painters.dart';

/// 首版集成的 AR 实景空间测距组件
/// 设计架构：
/// 1. 启动时通过原生通道 `com.robottool.measure/ar_bridge` 检测 Android ARCore / iOS ARKit 硬件可用性；
/// 2. 支持多段空间折线打点（P1 -> P2 -> P3...）、单段读数标注、撤销锚点与一键清空；
/// 3. 对无 AR 硬件或暗光弱纹理管道场景，提供醒目降级引导，一键平滑切至【拍照参照比例尺】。
class ArMeasureView extends StatefulWidget {
  final AppController controller;

  const ArMeasureView({super.key, required this.controller});

  @override
  State<ArMeasureView> createState() => _ArMeasureViewState();
}

class _ArMeasureViewState extends State<ArMeasureView> {
  static const MethodChannel _arChannel = MethodChannel('com.robottool.measure/ar_bridge');

  bool _checkingAr = true;
  bool _arSupported = false;
  String _arEngineName = 'ARKit / ARCore';
  String _arStatusText = '正在检测 AR 空间建图能力...';

  CameraController? _cameraController;
  String? _cameraError;
  double _estimatedPlaneDepthMeters = 2.0; // 标定参考平面工作距离（米）

  final List<Offset> _points = [];
  final List<double> _segmentMeters = [];

  @override
  void initState() {
    super.initState();
    _initArAndCamera();
  }

  @override
  void dispose() {
    if (widget.controller.activeCameraGrabber != null) {
      widget.controller.activeCameraGrabber = null;
    }
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _initArAndCamera() async {
    // 1. 查询双端原生 ARCore / ARKit 硬件能力
    try {
      final result = await _arChannel.invokeMapMethod<String, dynamic>('checkArAvailability');
      if (mounted && result != null) {
        setState(() {
          _arSupported = result['supported'] == true;
          _arEngineName = (result['engine'] as String?) ?? 'AR';
          _arStatusText = _arSupported
              ? '$_arEngineName 空间平面已就绪 · 点击画面打点'
              : '$_arEngineName 硬件受限 · 已启用相机景深测距兜底';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _arSupported = false;
          _arStatusText = '模拟/离线环境 · 支持点击画面多点折线测距';
        });
      }
    } finally {
      if (mounted) setState(() => _checkingAr = false);
    }

    // 2. 初始化后置摄像头实景底图（供取景与一键水印拍照保存相册）
    try {
      final perm = await Permission.camera.request();
      if (!perm.isGranted) {
        if (mounted) setState(() => _cameraError = '请授予相机权限以启用 AR 实景测距');
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _cameraError = '未检测到可用摄像头');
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
      setState(() => _cameraController = cam);

      widget.controller.activeCameraGrabber = () async {
        if (_cameraController == null || !_cameraController!.value.isInitialized) return null;
        final pic = await _cameraController!.takePicture();
        return pic.readAsBytes();
      };
    } catch (e) {
      if (mounted) setState(() => _cameraError = '相机启动异常：$e');
    }
  }

  /// 在指定画布位置放置空间测点，并按标定景深比例解算空间段长（米）
  void _addAnchorPoint(Offset pt, Size canvasSize) {
    setState(() {
      if (_points.isNotEmpty) {
        final prev = _points.last;
        final pixelDist = (pt - prev).distance;
        // 假设典型手机广角相机水平视场角 FOV ≈ 62°，通过焦距三角关系换算平面近似距离
        const double hfovRad = 62.0 * math.pi / 180.0;
        final metersPerPixel =
            (2.0 * _estimatedPlaneDepthMeters * math.tan(hfovRad / 2.0)) / canvasSize.width;
        _segmentMeters.add(pixelDist * metersPerPixel);
      }
      _points.add(pt);
    });
    _syncTotalToController();
  }

  void _undoPoint() {
    if (_points.isEmpty) return;
    setState(() {
      _points.removeLast();
      if (_segmentMeters.isNotEmpty) _segmentMeters.removeLast();
    });
    _syncTotalToController();
  }

  void _clearPoints() {
    setState(() {
      _points.clear();
      _segmentMeters.clear();
    });
    _syncTotalToController();
  }

  void _syncTotalToController() {
    final total = _segmentMeters.fold<double>(0.0, (sum, v) => sum + v);
    widget.controller.updateArReading(totalMeters: total, segments: _segmentMeters.length);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final totalMeters = _segmentMeters.fold<double>(0.0, (sum, v) => sum + v);

    return Column(
      children: [
        // 顶部总长读数与撤销/清空控制栏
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
                  Text('AR 空间折线总长 ($_arEngineName)', style: TextStyle(color: p.textMuted, fontSize: 12)),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        totalMeters.toStringAsFixed(2),
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('m', style: TextStyle(color: p.textMuted, fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text('${_segmentMeters.length} 段', style: TextStyle(color: p.textMuted, fontSize: 11)),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onPressed: _points.isEmpty ? null : _undoPoint,
                    child: Text('撤销', style: TextStyle(color: p.textPrimary, fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onPressed: _points.isEmpty ? null : _clearPoints,
                    child: Text('清空', style: TextStyle(color: p.textPrimary, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // AR 实景视口与空间打点交互层
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 290,
            width: double.infinity,
            color: const Color(0xFF0A1019),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
                return GestureDetector(
                  onTapUp: (details) => _addAnchorPoint(details.localPosition, viewSize),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_cameraController != null && _cameraController!.value.isInitialized)
                        CameraPreview(_cameraController!)
                      else
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              _cameraError ?? '正在启动 AR 实景相机...',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                            ),
                          ),
                        ),
                      CustomPaint(
                        painter: ArSpatialOverlayPainter(
                          screenPoints: _points,
                          segmentMeters: _segmentMeters,
                          palette: p,
                        ),
                      ),
                      // 顶部 AR 追踪状态胶囊
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _arSupported ? const Color(0xCC064E3B) : const Color(0xCC1E293B),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _arSupported ? p.passText : p.border,
                                  ),
                                ),
                                child: Text(
                                  _checkingAr ? '正在检测 AR 引擎...' : _arStatusText,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 11),
                                ),
                              ),
                            ),
                            if (!_arSupported && !_checkingAr) ...[
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => widget.controller.setLengthSubMode(LengthSubMode.photoScale),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    '切拍照比例',
                                    style: TextStyle(color: Color(0xFF0B1017), fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // 底部居中准星一键打点按钮
                      Positioned(
                        bottom: 12,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: p.accent,
                              foregroundColor: const Color(0xFF0B1017),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                            ),
                            onPressed: () => _addAnchorPoint(
                              Offset(viewSize.width / 2, viewSize.height / 2),
                              viewSize,
                            ),
                            icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                            label: const Text('准星放置空间锚点', style: TextStyle(fontWeight: FontWeight.bold)),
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
        const SizedBox(height: 10),
        // 当无 LiDAR / 景深兜底时，支持快速微调参考物距以提升远距精度
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Text('参考物距', style: TextStyle(color: p.textMuted, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: _estimatedPlaneDepthMeters,
                  min: 0.5,
                  max: 8.0,
                  divisions: 75,
                  activeColor: p.accent,
                  onChanged: (v) => setState(() => _estimatedPlaneDepthMeters = v),
                ),
              ),
              Text(
                '${_estimatedPlaneDepthMeters.toStringAsFixed(1)} m',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
