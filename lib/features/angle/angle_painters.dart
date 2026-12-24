import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/engineering_math.dart';

/// 抗磁陀螺仪相对偏转环形表盘画布
class AntiMagGyroPainter extends CustomPainter {
  final double relYawDeg;
  final AppPalette palette;

  AntiMagGyroPainter({required this.relYawDeg, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 4;
    final r = math.min(cx, cy) - 20;

    // 外圈刻度环
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()
        ..color = palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    for (int a = 0; a < 360; a += 10) {
      final rad = (a - 90) * math.pi / 180.0;
      final isMajor = a % 30 == 0;
      final inner = isMajor ? r - 12 : r - 6;
      canvas.drawLine(
        Offset(cx + math.cos(rad) * inner, cy + math.sin(rad) * inner),
        Offset(cx + math.cos(rad) * r, cy + math.sin(rad) * r),
        Paint()
          ..color = isMajor ? palette.textMuted : palette.border
          ..strokeWidth = isMajor ? 2 : 1,
      );
    }

    // 偏转高亮扇区
    final clamped = relYawDeg.clamp(-360.0, 360.0);
    final sweepRad = clamped * math.pi / 180.0;
    final ptrColor = relYawDeg >= 0 ? palette.accent : palette.amber;
    final sectorPath = Path()
      ..moveTo(cx, cy)
      ..arcTo(
        Rect.fromCircle(center: Offset(cx, cy), radius: r - 14),
        -math.pi / 2,
        sweepRad,
        false,
      )
      ..close();
    canvas.drawPath(sectorPath, Paint()..color = ptrColor.withAlpha(55));

    // 0° 基准虚线
    for (double dy = 0; dy < r - 8; dy += 10) {
      canvas.drawLine(
        Offset(cx, cy - dy),
        Offset(cx, cy - math.min(dy + 5, r - 8)),
        Paint()
          ..color = palette.textMuted
          ..strokeWidth = 1.5,
      );
    }

    // 实时偏转指针
    final endRad = -math.pi / 2 + sweepRad;
    canvas.drawLine(
      Offset(cx, cy),
      Offset(cx + math.cos(endRad) * (r - 12), cy + math.sin(endRad) * (r - 12)),
      Paint()
        ..color = ptrColor
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );

    // 中心数值圆盘
    canvas.drawCircle(Offset(cx, cy), 52, Paint()..color = palette.surface);
    canvas.drawCircle(
      Offset(cx, cy),
      52,
      Paint()
        ..color = ptrColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    _drawCenteredText(
      canvas,
      text: '${EngineeringMath.formatSigned(relYawDeg)}°',
      center: Offset(cx, cy - 6),
      style: TextStyle(color: palette.textPrimary, fontSize: 22, fontWeight: FontWeight.w800),
    );
    _drawCenteredText(
      canvas,
      text: '相对偏转',
      center: Offset(cx, cy + 18),
      style: TextStyle(color: palette.textMuted, fontSize: 12),
    );
    _drawCenteredText(
      canvas,
      text: '0°',
      center: Offset(cx, cy - r - 11),
      style: TextStyle(color: palette.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
    );
  }

  void _drawCenteredText(
    Canvas canvas, {
    required String text,
    required Offset center,
    required TextStyle style,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant AntiMagGyroPainter oldDelegate) {
    return oldDelegate.relYawDeg != relYawDeg || oldDelegate.palette != palette;
  }
}

/// 地磁绝对方位电子罗盘画布（带强磁干扰红圈警告态）
class CompassDialPainter extends CustomPainter {
  final double azimuthDeg;
  final bool isInterference;
  final AppPalette palette;

  CompassDialPainter({
    required this.azimuthDeg,
    required this.isInterference,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 8;
    final r = math.min(cx, cy) - 20;

    // 顶部红色机头指向三角
    final tri = Path()
      ..moveTo(cx, cy - r - 13)
      ..lineTo(cx - 7, cy - r - 2)
      ..lineTo(cx + 7, cy - r - 2)
      ..close();
    canvas.drawPath(tri, Paint()..color = palette.failText);

    // 旋转罗盘表盘
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(-azimuthDeg * math.pi / 180.0);

    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..color = isInterference ? palette.failText : palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    for (int a = 0; a < 360; a += 15) {
      final rad = (a - 90) * math.pi / 180.0;
      final isMain = a % 90 == 0;
      final inner = isMain ? r - 13 : r - 6;
      canvas.drawLine(
        Offset(math.cos(rad) * inner, math.sin(rad) * inner),
        Offset(math.cos(rad) * r, math.sin(rad) * r),
        Paint()
          ..color = a == 0 ? palette.failText : (isMain ? palette.textPrimary : palette.textMuted)
          ..strokeWidth = isMain ? 2.5 : 1.2,
      );
    }

    final cardinal = [
      ('N', 0.0, palette.failText),
      ('E', 90.0, palette.textPrimary),
      ('S', 180.0, palette.textPrimary),
      ('W', 270.0, palette.textPrimary),
    ];
    for (final (txt, ang, col) in cardinal) {
      final rad = (ang - 90) * math.pi / 180.0;
      final pos = Offset(math.cos(rad) * (r - 26), math.sin(rad) * (r - 26));
      final tp = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(color: col, fontSize: 15, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
    }
    canvas.restore();

    // 中心绝对方位读数圆盘
    canvas.drawCircle(Offset(cx, cy), 48, Paint()..color = palette.surface);
    canvas.drawCircle(
      Offset(cx, cy),
      48,
      Paint()
        ..color = isInterference ? palette.failText : palette.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    _drawCenteredText(
      canvas,
      text: '${azimuthDeg.toStringAsFixed(1)}°',
      center: Offset(cx, cy - 6),
      style: TextStyle(color: palette.textPrimary, fontSize: 21, fontWeight: FontWeight.w800),
    );
    _drawCenteredText(
      canvas,
      text: EngineeringMath.azimuthToDirectionLabel(azimuthDeg),
      center: Offset(cx, cy + 18),
      style: TextStyle(color: palette.accent, fontSize: 12, fontWeight: FontWeight.w600),
    );
  }

  void _drawCenteredText(
    Canvas canvas, {
    required String text,
    required Offset center,
    required TextStyle style,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CompassDialPainter oldDelegate) {
    return oldDelegate.azimuthDeg != azimuthDeg ||
        oldDelegate.isInterference != isInterference ||
        oldDelegate.palette != palette;
  }
}

/// 实景摄像头三点分划板量角器叠层画布
class ProtractorOverlayPainter extends CustomPainter {
  final Offset vertex;
  final Offset p1;
  final Offset p2;
  final AppPalette palette;

  ProtractorOverlayPainter({
    required this.vertex,
    required this.p1,
    required this.p2,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final a1 = math.atan2(p1.dy - vertex.dy, p1.dx - vertex.dx);
    final a2 = math.atan2(p2.dy - vertex.dy, p2.dx - vertex.dx);
    double diff = a2 - a1;
    while (diff > math.pi) {
      diff -= math.pi * 2;
    }
    while (diff < -math.pi) {
      diff += math.pi * 2;
    }

    // 夹角扇形填充
    final sector = Path()
      ..moveTo(vertex.dx, vertex.dy)
      ..arcTo(Rect.fromCircle(center: vertex, radius: 64), a1, diff, false)
      ..close();
    canvas.drawPath(sector, Paint()..color = palette.accent.withAlpha(65));

    // 两条测量射线
    canvas.drawLine(
      vertex,
      p1,
      Paint()
        ..color = palette.accent
        ..strokeWidth = 3,
    );
    canvas.drawLine(
      vertex,
      p2,
      Paint()
        ..color = palette.amber
        ..strokeWidth = 3,
    );

    // O / A / B 拖拽手柄
    final handles = [
      (vertex, Colors.white, 'O'),
      (p1, palette.accent, 'A'),
      (p2, palette.amber, 'B'),
    ];
    for (final (pt, col, label) in handles) {
      canvas.drawCircle(pt, 14, Paint()..color = const Color(0xCC0F172A));
      canvas.drawCircle(
        pt,
        14,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant ProtractorOverlayPainter oldDelegate) {
    return oldDelegate.vertex != vertex || oldDelegate.p1 != p1 || oldDelegate.p2 != p2;
  }
}
