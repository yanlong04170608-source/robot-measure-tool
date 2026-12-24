import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';

import '../models/measurement_models.dart';

/// 现场工程水印合成与系统相册直存服务
/// 特点：
/// 1. 100% 纯离线离屏 Canvas 渲染，支持叠加在真实相机实拍底图或高对比工业背景上；
/// 2. 水印信息涵盖：测量模块名、超大主读数、副读数明细、PASS/FAIL 工程印章、基准说明与精确时间戳；
/// 3. 调用 Gal 直接写入 Android / iOS 系统相册（RobotMeasureTool 专辑）。
class WatermarkPhotoService {
  static const String albumName = 'RobotMeasureTool';

  /// 合成水印 PNG 字节并保存至手机系统相册
  Future<SavedWatermarkPhoto> captureAndSave({
    required MeasurementSnapshot snapshot,
    required bool isHoldLocked,
    ToleranceResult? toleranceResult,
    Uint8List? backgroundPhotoBytes,
  }) async {
    final now = DateTime.now();
    final pngBytes = await _renderWatermarkPng(
      snapshot: snapshot,
      capturedAt: now,
      isHoldLocked: isHoldLocked,
      toleranceResult: toleranceResult,
      backgroundPhotoBytes: backgroundPhotoBytes,
    );

    // 尝试申请相册写入权限并写入系统相册
    final hasAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasAccess) {
      await Gal.requestAccess(toAlbum: true);
    }
    await Gal.putImageBytes(
      pngBytes,
      album: albumName,
      name: 'robot_measure_${now.millisecondsSinceEpoch}',
    );

    return SavedWatermarkPhoto(
      id: '${now.millisecondsSinceEpoch}',
      title: snapshot.moduleTitle,
      valueText: snapshot.primaryText,
      capturedAt: now,
      pngBytes: pngBytes,
      isPass: toleranceResult?.isPass,
    );
  }

  /// 离屏绘制高清工程水印图（1080 × 1440，3:4 标准工程取证比例）
  Future<Uint8List> _renderWatermarkPng({
    required MeasurementSnapshot snapshot,
    required DateTime capturedAt,
    required bool isHoldLocked,
    ToleranceResult? toleranceResult,
    Uint8List? backgroundPhotoBytes,
  }) async {
    const double width = 1080;
    const double height = 1440;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    // 1. 绘制底图：若有实时相机画面则等比裁切铺满，否则绘制高对比工程背景网格
    if (backgroundPhotoBytes != null && backgroundPhotoBytes.isNotEmpty) {
      final codec = await ui.instantiateImageCodec(backgroundPhotoBytes);
      final frame = await codec.getNextFrame();
      final bgImg = frame.image;
      _drawCoverImage(canvas, bgImg, const Size(width, height));
    } else {
      _drawEngineeringFallbackBackground(canvas, width, height, snapshot.moduleTitle);
    }

    // 2. 右上角印制 PASS / FAIL 工程校验章（开启公差时）
    if (toleranceResult != null) {
      _drawToleranceStamp(canvas, width, toleranceResult);
    }

    // 3. 左下角高辨识度工程信息水印卡片
    _drawWatermarkCard(
      canvas: canvas,
      width: width,
      height: height,
      snapshot: snapshot,
      capturedAt: capturedAt,
      isHoldLocked: isHoldLocked,
      toleranceResult: toleranceResult,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('工程水印 PNG 编码失败');
    }
    return byteData.buffer.asUint8List();
  }

  void _drawCoverImage(Canvas canvas, ui.Image image, Size target) {
    final imgRatio = image.width / image.height;
    final targetRatio = target.width / target.height;
    Rect srcRect;
    if (imgRatio > targetRatio) {
      final cropW = image.height * targetRatio;
      srcRect = Rect.fromLTWH((image.width - cropW) / 2, 0, cropW, image.height.toDouble());
    } else {
      final cropH = image.width / targetRatio;
      srcRect = Rect.fromLTWH(0, (image.height - cropH) / 2, image.width.toDouble(), cropH);
    }
    canvas.drawImageRect(
      image,
      srcRect,
      Rect.fromLTWH(0, 0, target.width, target.height),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  void _drawEngineeringFallbackBackground(
    Canvas canvas,
    double width,
    double height,
    String title,
  ) {
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF090D16)],
      ).createShader(Rect.fromLTWH(0, 0, width, height));
    canvas.drawRect(Rect.fromLTWH(0, 0, width, height), bgPaint);

    // 工业网格参考线
    final gridPaint = Paint()
      ..color = const Color(0x2294A3B8)
      ..strokeWidth = 1.5;
    for (double x = 90; x < width; x += 90) {
      canvas.drawLine(Offset(x, 0), Offset(x, height), gridPaint);
    }
    for (double y = 90; y < height; y += 90) {
      canvas.drawLine(Offset(0, y), Offset(width, y), gridPaint);
    }

    // 中心标识文字
    _drawText(
      canvas,
      text: '机器人现场测试仪表快照',
      offset: Offset(width / 2, height * 0.34),
      style: const TextStyle(
        color: Color(0xCC22D3EE),
        fontSize: 34,
        fontWeight: FontWeight.bold,
      ),
      centerHorizontal: true,
    );
    _drawText(
      canvas,
      text: title,
      offset: Offset(width / 2, height * 0.39),
      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 28),
      centerHorizontal: true,
    );
  }

  void _drawToleranceStamp(Canvas canvas, double width, ToleranceResult result) {
    final color = result.isPass ? const Color(0xFF34D399) : const Color(0xFFF87171);
    final fill = result.isPass ? const Color(0x3310B981) : const Color(0x38EF4444);

    canvas.save();
    canvas.translate(width - 185, 145);
    canvas.rotate(-0.14);

    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-125, -52, 250, 104),
      const Radius.circular(18),
    );
    canvas.drawRRect(rect, Paint()..color = fill);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    _drawText(
      canvas,
      text: result.isPass ? 'PASS' : 'FAIL',
      offset: const Offset(0, -28),
      style: TextStyle(
        color: color,
        fontSize: 50,
        fontWeight: FontWeight.w900,
        letterSpacing: 3,
      ),
      centerHorizontal: true,
    );
    canvas.restore();
  }

  void _drawWatermarkCard({
    required Canvas canvas,
    required double width,
    required double height,
    required MeasurementSnapshot snapshot,
    required DateTime capturedAt,
    required bool isHoldLocked,
    ToleranceResult? toleranceResult,
  }) {
    const double pad = 42;
    const double cardH = 380;
    final cardRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pad, height - cardH - pad, width - pad * 2, cardH),
      const Radius.circular(26),
    );

    canvas.drawRRect(cardRect, Paint()..color = const Color(0xDE090E17));
    canvas.drawRRect(
      cardRect,
      Paint()
        ..color = const Color(0xA622D3EE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // 左侧状态高亮条
    final barColor = toleranceResult == null
        ? const Color(0xFF22D3EE)
        : (toleranceResult.isPass ? const Color(0xFF34D399) : const Color(0xFFF87171));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad + 22, height - cardH - pad + 28, 12, cardH - 56),
        const Radius.circular(6),
      ),
      Paint()..color = barColor,
    );

    final double textX = pad + 56;
    final double baseTop = height - cardH - pad;

    _drawText(
      canvas,
      text: '机器人测仪工程水印 · ${snapshot.moduleTitle}',
      offset: Offset(textX, baseTop + 30),
      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 28, fontWeight: FontWeight.w600),
    );

    _drawText(
      canvas,
      text: snapshot.primaryText,
      offset: Offset(textX, baseTop + 82),
      style: const TextStyle(
        color: Color(0xFF22D3EE),
        fontSize: 88,
        fontWeight: FontWeight.bold,
      ),
    );

    _drawText(
      canvas,
      text: snapshot.subText,
      offset: Offset(textX, baseTop + 196),
      style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 32, fontWeight: FontWeight.w500),
    );

    final extraLine = toleranceResult != null
        ? '${snapshot.extraNote}  |  公差 ${toleranceResult.minVal}~${toleranceResult.maxVal}${toleranceResult.unit} (${toleranceResult.isPass ? 'PASS' : 'FAIL'})'
        : snapshot.extraNote;
    _drawText(
      canvas,
      text: extraLine,
      offset: Offset(textX, baseTop + 252),
      style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 26),
      maxWidth: width - pad * 2 - 84,
    );

    final ts = _formatTimestamp(capturedAt);
    _drawText(
      canvas,
      text: '拍摄时间: $ts   |   ${isHoldLocked ? 'HOLD 锁定取数' : '实时采样'}',
      offset: Offset(textX, baseTop + 310),
      style: const TextStyle(color: Color(0xFF64748B), fontSize: 24),
    );
  }

  void _drawText(
    Canvas canvas, {
    required String text,
    required Offset offset,
    required TextStyle style,
    bool centerHorizontal = false,
    double maxWidth = 960,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth);

    final dx = centerHorizontal ? offset.dx - tp.width / 2 : offset.dx;
    tp.paint(canvas, Offset(dx, offset.dy));
  }

  String _formatTimestamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}
