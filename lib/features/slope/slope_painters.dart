import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 单轴侧立测坡高刷仿真画布（阻尼水平气泡管 + 实时斜坡角度扇区）
class SingleAxisSlopePainter extends CustomPainter {
  final double pitchDeg;
  final AppPalette palette;

  SingleAxisSlopePainter({required this.pitchDeg, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.62;
    final isLevel = pitchDeg.abs() <= 0.3;

    // 1. 顶部液位气泡管外框
    const double tubeW = 240;
    const double tubeH = 24;
    final tubeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, 22), width: tubeW, height: tubeH),
      const Radius.circular(12),
    );
    canvas.drawRRect(tubeRect, Paint()..color = palette.bg);
    canvas.drawRRect(
      tubeRect,
      Paint()
        ..color = palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // 气泡管中心零度双刻线
    final markPaint = Paint()
      ..color = palette.textMuted
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(cx - 16, 10), Offset(cx - 16, 34), markPaint);
    canvas.drawLine(Offset(cx + 16, 10), Offset(cx + 16, 34), markPaint);

    // 动态液位气泡
    final norm = (pitchDeg / 30.0).clamp(-1.0, 1.0);
    final bubbleX = cx + norm * (tubeW / 2 - 20);
    final bubbleColor = isLevel ? palette.passText : palette.accent;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(bubbleX, 22), width: 28, height: 16),
      Paint()..color = bubbleColor,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(bubbleX - 4, 19), width: 10, height: 5),
      Paint()..color = const Color(0x73FFFFFF),
    );

    // 2. 水平参考虚线
    final dashPaint = Paint()
      ..color = palette.border
      ..strokeWidth = 1.5;
    for (double x = 18; x < size.width - 18; x += 12) {
      canvas.drawLine(Offset(x, cy), Offset(math.min(x + 6, size.width - 18), cy), dashPaint);
    }

    // 3. 实时斜坡角度扇区与基准线段
    final rad = -(pitchDeg.clamp(-45.0, 45.0) * math.pi / 180.0);
    const double radius = 78;
    final sectorPath = Path()
      ..moveTo(cx, cy)
      ..lineTo(cx + radius, cy)
      ..arcTo(Rect.fromCircle(center: Offset(cx, cy), radius: radius), 0, rad, false)
      ..close();
    canvas.drawPath(sectorPath, Paint()..color = palette.accentSoft);

    final lineLen = size.width * 0.38;
    final p1 = Offset(cx - math.cos(rad) * lineLen, cy - math.sin(rad) * lineLen);
    final p2 = Offset(cx + math.cos(rad) * lineLen, cy + math.sin(rad) * lineLen);
    canvas.drawLine(
      p1,
      p2,
      Paint()
        ..color = bubbleColor
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // 中心圆心
    canvas.drawCircle(Offset(cx, cy), 5.5, Paint()..color = palette.surface);
    canvas.drawCircle(
      Offset(cx, cy),
      5.5,
      Paint()
        ..color = bubbleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant SingleAxisSlopePainter oldDelegate) {
    return oldDelegate.pitchDeg != pitchDeg || oldDelegate.palette != palette;
  }
}

/// 双轴平放二维十字靶心水平仪画布（Pitch 前后俯仰 + Roll 左右侧倾）
class DualAxisBubblePainter extends CustomPainter {
  final double pitchDeg;
  final double rollDeg;
  final AppPalette palette;

  DualAxisBubblePainter({
    required this.pitchDeg,
    required this.rollDeg,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(cx, cy) - 6;

    // 背景靶心圆盘
    canvas.drawCircle(Offset(cx, cy), r, Paint()..color = palette.bg);
    final ringPaint = Paint()
      ..color = palette.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(Offset(cx, cy), r, ringPaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.66, ringPaint);
    canvas.drawCircle(Offset(cx, cy), r * 0.33, ringPaint);

    // 十字轴线
    canvas.drawLine(Offset(cx - r, cy), Offset(cx + r, cy), ringPaint);
    canvas.drawLine(Offset(cx, cy - r), Offset(cx, cy + r), ringPaint);

    // 计算二维气泡偏移量（满量程 30°）
    double dx = (rollDeg / 30.0) * (r - 14);
    double dy = (-pitchDeg / 30.0) * (r - 14);
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist > r - 14) {
      dx = dx / dist * (r - 14);
      dy = dy / dist * (r - 14);
    }

    final isLevel = pitchDeg.abs() <= 0.4 && rollDeg.abs() <= 0.4;
    final bColor = isLevel ? palette.passText : palette.accent;

    canvas.drawCircle(Offset(cx + dx, cy + dy), 12, Paint()..color = bColor);
    canvas.drawCircle(Offset(cx + dx - 3.5, cy + dy - 3.5), 3.8, Paint()..color = const Color(0x73FFFFFF));

    // 中心容差圈
    canvas.drawCircle(
      Offset(cx, cy),
      14,
      Paint()
        ..color = isLevel ? palette.passText : palette.amber
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant DualAxisBubblePainter oldDelegate) {
    return oldDelegate.pitchDeg != pitchDeg ||
        oldDelegate.rollDeg != rollDeg ||
        oldDelegate.palette != palette;
  }
}
