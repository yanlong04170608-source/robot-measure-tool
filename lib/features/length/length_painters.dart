import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 屏幕高精度双游标卡尺画布
class VernierCaliperPainter extends CustomPainter {
  final double y1;
  final double y2;
  final double logicalPxPerMm;
  final bool useCm;
  final AppPalette palette;

  VernierCaliperPainter({
    required this.y1,
    required this.y2,
    required this.logicalPxPerMm,
    required this.useCm,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 背景色
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), Paint()..color = palette.bg);

    const double topPad = 14.0;
    final int maxMm = ((size.height - topPad * 2) / logicalPxPerMm).floor();

    // 绘制左侧毫米 / 厘米精密刻度尺
    for (int mm = 0; mm <= maxMm; mm++) {
      final y = topPad + mm * logicalPxPerMm;
      final isCm = mm % 10 == 0;
      final isHalf = mm % 5 == 0 && !isCm;
      final tickLen = isCm ? 36.0 : (isHalf ? 24.0 : 14.0);

      canvas.drawLine(
        Offset(0, y),
        Offset(tickLen, y),
        Paint()
          ..color = isCm ? palette.textPrimary : palette.textMuted
          ..strokeWidth = isCm ? 1.8 : 1.0,
      );

      if (isCm) {
        final tp = TextPainter(
          text: TextSpan(
            text: useCm ? '${mm ~/ 10}' : '$mm',
            style: TextStyle(color: palette.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(tickLen + 6, y - tp.height / 2));
      }
    }

    final topY = math.min(y1, y2);
    final botY = math.max(y1, y2);

    // 夹取范围半透明高亮带
    canvas.drawRect(
      Rect.fromLTRB(62, topY, size.width, botY),
      Paint()..color = palette.accentSoft,
    );

    // 中心尺寸标距线与浮动读数胶囊
    final midX = size.width * 0.56;
    canvas.drawLine(
      Offset(midX, topY + 3),
      Offset(midX, botY - 3),
      Paint()
        ..color = palette.accent
        ..strokeWidth = 1.6,
    );

    final mmVal = (y2 - y1).abs() / logicalPxPerMm;
    final labelTxt = useCm ? '${(mmVal / 10.0).toStringAsFixed(2)} cm' : '${mmVal.toStringAsFixed(1)} mm';
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(midX, (topY + botY) / 2), width: 96, height: 28),
      const Radius.circular(7),
    );
    canvas.drawRRect(badgeRect, Paint()..color = palette.surface);
    canvas.drawRRect(
      badgeRect,
      Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final valTp = TextPainter(
      text: TextSpan(
        text: labelTxt,
        style: TextStyle(color: palette.accent, fontSize: 13, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    valTp.paint(canvas, Offset(midX - valTp.width / 2, (topY + botY) / 2 - valTp.height / 2));

    // 上下双可拖拽卡爪线与右侧标签手柄
    _drawJawLine(canvas, size.width, y1, palette.accent, '基准线');
    _drawJawLine(canvas, size.width, y2, palette.amber, '游标线');
  }

  void _drawJawLine(Canvas canvas, double width, double y, Color color, String tag) {
    canvas.drawLine(
      Offset(0, y),
      Offset(width, y),
      Paint()
        ..color = color
        ..strokeWidth = 2.6,
    );
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(width - 70, y - 12, 64, 24),
      const Radius.circular(12),
    );
    canvas.drawRRect(pill, Paint()..color = color);

    final tp = TextPainter(
      text: TextSpan(
        text: tag,
        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 12, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(width - 38 - tp.width / 2, y - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant VernierCaliperPainter oldDelegate) {
    return oldDelegate.y1 != y1 ||
        oldDelegate.y2 != y2 ||
        oldDelegate.logicalPxPerMm != logicalPxPerMm ||
        oldDelegate.useCm != useCm ||
        oldDelegate.palette != palette;
  }
}

/// 拍照参照比例尺叠层画布（蓝线标定已知参照物，橙线测量管道内径/障碍物目标）
class PhotoScaleOverlayPainter extends CustomPainter {
  final Offset refA;
  final Offset refB;
  final Offset tgtA;
  final Offset tgtB;
  final double refMm;
  final double targetMm;

  PhotoScaleOverlayPainter({
    required this.refA,
    required this.refB,
    required this.tgtA,
    required this.tgtB,
    required this.refMm,
    required this.targetMm,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _drawLineWithHandles(canvas, refA, refB, const Color(0xFF38BDF8), '参照 ${refMm.toStringAsFixed(0)}mm');
    _drawLineWithHandles(canvas, tgtA, tgtB, const Color(0xFFFBBF24), '${targetMm.toStringAsFixed(1)}mm');
  }

  void _drawLineWithHandles(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color,
    String label,
  ) {
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );

    for (final pt in [a, b]) {
      canvas.drawCircle(pt, 11, Paint()..color = const Color(0xCC0F172A));
      canvas.drawCircle(
        pt,
        11,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
    }

    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 - 18);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: mid, width: tp.width + 16, height: 22),
      const Radius.circular(6),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xDF0F172A));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant PhotoScaleOverlayPainter oldDelegate) {
    return oldDelegate.refA != refA ||
        oldDelegate.refB != refB ||
        oldDelegate.tgtA != tgtA ||
        oldDelegate.tgtB != tgtB ||
        oldDelegate.refMm != refMm ||
        oldDelegate.targetMm != targetMm;
  }
}

/// AR 实景空间折线打点标注画布
class ArSpatialOverlayPainter extends CustomPainter {
  final List<Offset> screenPoints;
  final List<double> segmentMeters;
  final AppPalette palette;

  ArSpatialOverlayPainter({
    required this.screenPoints,
    required this.segmentMeters,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 中心空间捕捉十字准星
    canvas.drawCircle(
      center,
      18,
      Paint()
        ..color = const Color(0xB3FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(center, 3.5, Paint()..color = palette.accent);

    // 绘制已打点空间折线与各段米数标签
    for (int i = 1; i < screenPoints.length; i++) {
      final a = screenPoints[i - 1];
      final b = screenPoints[i];
      canvas.drawLine(
        a,
        b,
        Paint()
          ..color = palette.accent
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );

      final segVal = i - 1 < segmentMeters.length ? segmentMeters[i - 1] : 0.0;
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 - 16);
      final tp = TextPainter(
        text: TextSpan(
          text: '${segVal.toStringAsFixed(2)} m',
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: mid, width: tp.width + 14, height: 22),
        const Radius.circular(6),
      );
      canvas.drawRRect(box, Paint()..color = const Color(0xE60F172A));
      canvas.drawRRect(
        box,
        Paint()
          ..color = palette.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      tp.paint(canvas, Offset(mid.dx - tp.width / 2, mid.dy - tp.height / 2));
    }

    // 绘制空间锚点圆环与编号
    for (int i = 0; i < screenPoints.length; i++) {
      final pt = screenPoints[i];
      canvas.drawCircle(pt, 7.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        pt,
        7.5,
        Paint()
          ..color = palette.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: 'P${i + 1}',
          style: TextStyle(color: palette.accent, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy + 11));
    }
  }

  @override
  bool shouldRepaint(covariant ArSpatialOverlayPainter oldDelegate) {
    return oldDelegate.screenPoints != screenPoints ||
        oldDelegate.segmentMeters != segmentMeters ||
        oldDelegate.palette != palette;
  }
}
