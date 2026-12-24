import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/models/measurement_models.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/engineering_math.dart';
import '../state/app_controller.dart';

/// 根据当前所在模块打开对应校准向导：
/// - 长度模块：打开标准银行卡（85.60 mm）屏幕 DPI 比例校准
/// - 坡度/角度模块：打开手机后置镜头凸起 180° 正反对消校准向导
Future<void> showCalibrationDialog(
  BuildContext context,
  AppController controller,
) async {
  if (controller.currentTab == MainModuleTab.length) {
    await _showBankCardDpiCalibrationSheet(context, controller);
  } else {
    await _showLensOffset180CalibrationSheet(context, controller);
  }
}

/// 标准银行卡（85.60 mm）屏幕游标卡尺 DPI 校准抽屉
Future<void> _showBankCardDpiCalibrationSheet(
  BuildContext context,
  AppController controller,
) async {
  double pxPerMm = controller.calibration.logicalPxPerMm;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final p = ctx.palette;
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final maxCardBoxWidth = MediaQuery.of(ctx).size.width - 48;
          // 按标准银行卡短边 53.98mm 竖向/或 50mm 标尺段对齐，确保窄屏手机也完全放得下
          const double refShortSideMm = 53.98;
          final displayWidth = (refShortSideMm * pxPerMm).clamp(120.0, maxCardBoxWidth);

          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '银行卡屏幕 DPI 精密校准',
                      style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close, color: p.textMuted),
                    ),
                  ],
                ),
                Text(
                  '将实体标准银行卡（短边标准宽度 53.98 mm）紧贴下方参考框边缘，拖动滑块严丝合缝对齐即可永久保存精确 DPI 系数。',
                  style: TextStyle(color: p.textMuted, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    width: displayWidth,
                    height: 92,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.accent, width: 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '53.98 mm',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '实体银行卡短边对齐框',
                          style: TextStyle(color: p.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Slider(
                  value: pxPerMm.clamp(4.0, 9.0),
                  min: 4.0,
                  max: 9.0,
                  activeColor: p.accent,
                  onChanged: (v) => setModalState(() => pxPerMm = v),
                ),
                Center(
                  child: Text(
                    '当前比例系数：${pxPerMm.toStringAsFixed(2)} 逻辑像素 / mm',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: const Color(0xFF0B1017),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      await controller.updateCalibration(
                        controller.calibration.copyWith(logicalPxPerMm: pxPerMm),
                      );
                      controller.onFeedbackMessage?.call('银行卡 DPI 比例校准已离线保存');
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('保存 DPI 校准', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// 手机后置镜头凸起 180° 正反对消校准向导
Future<void> _showLensOffset180CalibrationSheet(
  BuildContext context,
  AppController controller,
) async {
  double? step1Pitch;
  double? step1Roll;
  double? step2Pitch;
  double? step2Roll;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final p = ctx.palette;
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final raw = controller.rawReading;
          final readyToCommit = step1Pitch != null && step2Pitch != null;
          final computedPitchOffset = readyToCommit
              ? EngineeringMath.calcLensOffset180(step1Pitch!, step2Pitch!)
              : null;
          final computedRollOffset = readyToCommit
              ? EngineeringMath.calcLensOffset180(step1Roll!, step2Roll!)
              : null;

          return Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '镜头凸起 180° 正反对消校准',
                      style: TextStyle(color: p.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close, color: p.textMuted),
                    ),
                  ],
                ),
                Text(
                  '现代手机镜头凸起与保护壳平放时会自带 1°~3° 倾角。在同一平整桌面正向、水平旋转 180° 各采一次，无需绝对水平面即可精准扣除机械零偏。',
                  style: TextStyle(color: p.textMuted, fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('当前已生效零偏 (Pitch / Roll)', style: TextStyle(color: p.textMuted, fontSize: 12)),
                          Text(
                            '${EngineeringMath.formatSigned(controller.calibration.lensPitchOffsetDeg, decimals: 2)}° / ${EngineeringMath.formatSigned(controller.calibration.lensRollOffsetDeg, decimals: 2)}°',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('第 1 步：正向平放桌面采样', style: TextStyle(color: p.textPrimary, fontSize: 13)),
                          FilledButton.tonal(
                            onPressed: () => setModalState(() {
                              step1Pitch = raw.pitchDeg;
                              step1Roll = raw.rollDeg;
                            }),
                            child: Text(step1Pitch == null
                                ? '采集第 1 步'
                                : '已采 ${EngineeringMath.formatSigned(step1Pitch!)}°'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('第 2 步：原地旋转 180° 采样', style: TextStyle(color: p.textPrimary, fontSize: 13)),
                          FilledButton.tonal(
                            onPressed: step1Pitch == null
                                ? null
                                : () => setModalState(() {
                                      step2Pitch = raw.pitchDeg;
                                      step2Roll = raw.rollDeg;
                                    }),
                            child: Text(step2Pitch == null
                                ? '采集第 2 步'
                                : '已采 ${EngineeringMath.formatSigned(step2Pitch!)}°'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (computedPitchOffset != null && computedRollOffset != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '解算机械零偏：Pitch ${EngineeringMath.formatSigned(computedPitchOffset, decimals: 2)}° · Roll ${EngineeringMath.formatSigned(computedRollOffset, decimals: 2)}°',
                    style: TextStyle(
                      color: p.passText,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          side: BorderSide(color: p.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          await controller.updateCalibration(
                            controller.calibration.copyWith(
                              lensPitchOffsetDeg: 0.0,
                              lensRollOffsetDeg: 0.0,
                            ),
                          );
                          controller.onFeedbackMessage?.call('已清除机械零偏补偿');
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                        child: Text('清除零偏', style: TextStyle(color: p.textPrimary)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: const Color(0xFF0B1017),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: !readyToCommit
                            ? null
                            : () async {
                                await controller.updateCalibration(
                                  controller.calibration.copyWith(
                                    lensPitchOffsetDeg: computedPitchOffset,
                                    lensRollOffsetDeg: computedRollOffset,
                                  ),
                                );
                                controller.onFeedbackMessage?.call('180° 镜头凸起零偏补偿已离线保存');
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                        child: const Text('写入零偏补偿', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
