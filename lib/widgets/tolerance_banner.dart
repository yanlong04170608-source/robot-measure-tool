import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/models/measurement_models.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/engineering_math.dart';
import '../state/app_controller.dart';

/// 全局顶部公差 PASS / FAIL 判定状态横幅
class ToleranceBanner extends StatelessWidget {
  final ToleranceResult? result;

  const ToleranceBanner({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final res = result;
    if (res == null) return const SizedBox.shrink();

    final p = context.palette;
    final bgColor = res.isPass ? p.passBg : p.failBg;
    final borderColor = res.isPass ? p.passBorder : p.failBorder;
    final fgColor = res.isPass ? p.passText : p.failText;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: fgColor,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              res.isPass ? 'PASS' : 'FAIL',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '允许公差：${res.minVal.toStringAsFixed(1)}${res.unit} ~ ${res.maxVal.toStringAsFixed(1)}${res.unit}',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fgColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            res.isPass ? '达标' : '超差 ${EngineeringMath.formatSigned(res.delta)}${res.unit}',
            style: TextStyle(
              color: fgColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 弹出公差上下限设置抽屉
Future<void> showToleranceSettingsSheet(
  BuildContext context,
  AppController controller,
) async {
  final snapshot = controller.buildCurrentSnapshot();
  final cfg = controller.toleranceConfig;

  bool enabled = cfg.enabled;
  final minCtrl = TextEditingController(text: cfg.minVal.toStringAsFixed(1));
  final maxCtrl = TextEditingController(text: cfg.maxVal.toStringAsFixed(1));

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
          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              16,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '公差判定设置 (PASS / FAIL)',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(Icons.close, color: p.textMuted),
                    ),
                  ],
                ),
                Text(
                  '当前单位：${snapshot.unit}。开启后实测值位于区间内显示绿色 PASS，超出显示红色 FAIL。',
                  style: TextStyle(color: p.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: SwitchListTile(
                    title: Text(
                      '开启公差自动判定',
                      style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    value: enabled,
                    activeColor: p.accent,
                    onChanged: (v) => setModalState(() => enabled = v),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          labelText: '允许下限 (${snapshot.unit})',
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: maxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                        style: TextStyle(
                          color: p.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          labelText: '允许上限 (${snapshot.unit})',
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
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
                    onPressed: () {
                      final minVal = double.tryParse(minCtrl.text.trim()) ?? cfg.minVal;
                      final maxVal = double.tryParse(maxCtrl.text.trim()) ?? cfg.maxVal;
                      controller.updateTolerance(
                        ToleranceConfig(enabled: enabled, minVal: minVal, maxVal: maxVal),
                      );
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('保存并应用', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  minCtrl.dispose();
  maxCtrl.dispose();
}
