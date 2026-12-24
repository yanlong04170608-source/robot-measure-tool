import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/models/measurement_models.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/engineering_math.dart';
import '../../state/app_controller.dart';
import 'slope_painters.dart';

/// 模块三：倾斜坡度页面
/// 包含：
/// 1. 侧立单轴测坡（角度 ° / 百分比 % / 市政管道千分比 ‰ 三单位实时同显与点击互换）；
/// 2. 平放双轴姿态（Pitch 俯仰 + Roll 横滚二维靶心 + 车载 IMU 误差实时比对）；
/// 3. 极限爬坡角峰值捕捉（Peak Hold）与任意斜面相对归零（Tare）。
class SlopePage extends StatefulWidget {
  final AppController controller;

  const SlopePage({super.key, required this.controller});

  @override
  State<SlopePage> createState() => _SlopePageState();
}

class _SlopePageState extends State<SlopePage> {
  final TextEditingController _imuPitchCtrl = TextEditingController(text: '0.0');
  final TextEditingController _imuRollCtrl = TextEditingController(text: '0.0');

  @override
  void dispose() {
    _imuPitchCtrl.dispose();
    _imuRollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final eff = ctrl.effectiveReading;
    final pitch = eff.pitchDeg;
    final roll = eff.rollDeg;
    final pct = EngineeringMath.degToPercent(pitch);
    final permille = EngineeringMath.degToPermille(pitch);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 顶部视图切换与峰值开关
        Row(
          children: [
            Expanded(
              child: Container(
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
                      label: '侧立测坡 (单轴)',
                      active: ctrl.slopeSubMode == SlopeSubMode.singleAxis,
                      onTap: () => ctrl.setSlopeSubMode(SlopeSubMode.singleAxis),
                    ),
                    _buildSubTab(
                      context,
                      label: '平放姿态 (双轴)',
                      active: ctrl.slopeSubMode == SlopeSubMode.dualAxis,
                      onTap: () => ctrl.setSlopeSubMode(SlopeSubMode.dualAxis),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: ctrl.togglePeakHold,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: ctrl.peakEnabled ? p.amber.withAlpha(36) : p.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: ctrl.peakEnabled ? p.amber : p.border),
                ),
                child: Text(
                  ctrl.peakEnabled ? '峰值:开' : '峰值:关',
                  style: TextStyle(
                    color: ctrl.peakEnabled ? p.amber : p.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 主视图区域：单轴 vs 双轴
        if (ctrl.slopeSubMode == SlopeSubMode.singleAxis)
          _buildSingleAxisView(context, pitch, pct, permille)
        else
          _buildDualAxisView(context, pitch, roll, pct, permille),

        // 极限爬坡峰值栏（开启 Peak Hold 时显示）
        if (ctrl.peakEnabled) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.amber.withAlpha(140)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '极限爬坡峰值捕捉中 (Peak Hold)',
                      style: TextStyle(color: p.amber, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '最大俯仰 ${EngineeringMath.formatSigned(ctrl.peakMaxPitchDeg)}°  ·  最大侧倾 ${ctrl.peakMaxRollDeg.abs().toStringAsFixed(1)}°',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                  onPressed: ctrl.resetPeakHold,
                  child: Text('清零', style: TextStyle(color: p.textPrimary, fontSize: 12)),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),
        // 相对归零 Tare 操作栏
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.surfaceElevated,
                  side: BorderSide(color: p.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: ctrl.setSlopeTareHere,
                icon: Icon(Icons.exposure_zero, color: p.accent, size: 18),
                label: Text('相对归零 (Tare)', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: p.surfaceElevated,
                side: BorderSide(color: p.border),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: ctrl.clearSlopeTare,
              child: Text('恢复绝对零点', style: TextStyle(color: p.textMuted)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSingleAxisView(BuildContext context, double pitch, double pct, double permille) {
    final p = context.palette;
    final ctrl = widget.controller;

    String mainReadout = '${EngineeringMath.formatSigned(pitch)}°';
    if (ctrl.slopeUnit == SlopeUnit.percent) {
      mainReadout = '${EngineeringMath.formatSigned(pct)}%';
    } else if (ctrl.slopeUnit == SlopeUnit.permille) {
      mainReadout = '${EngineeringMath.formatSigned(permille)}‰';
    }

    final dirLabel = pitch.abs() < 0.2 ? '水平 ═' : (pitch > 0 ? '上坡 ↗' : '下坡 ↘');
    final tareInfo = ctrl.slopeTarePitchDeg != 0
        ? '相对基准 (原 ${EngineeringMath.formatSigned(ctrl.slopeTarePitchDeg)}°)'
        : (ctrl.calibration.lensPitchOffsetDeg != 0
            ? '镜头补偿 ${EngineeringMath.formatSigned(ctrl.calibration.lensPitchOffsetDeg)}°'
            : '绝对重力水平基准');

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(dirLabel, style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                  Text(tareInfo, style: TextStyle(color: p.textMuted, fontSize: 12)),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  mainReadout,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 52,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Divider(color: p.border, height: 1),
              const SizedBox(height: 10),
              // 三种工程单位一键切换卡片
              Row(
                children: [
                  _buildUnitTile(
                    context,
                    title: '角度 (°)',
                    value: '${EngineeringMath.formatSigned(pitch)}°',
                    selected: ctrl.slopeUnit == SlopeUnit.degree,
                    onTap: () => ctrl.setSlopeUnit(SlopeUnit.degree),
                  ),
                  const SizedBox(width: 8),
                  _buildUnitTile(
                    context,
                    title: '百分比 (%)',
                    value: '${EngineeringMath.formatSigned(pct)}%',
                    selected: ctrl.slopeUnit == SlopeUnit.percent,
                    onTap: () => ctrl.setSlopeUnit(SlopeUnit.percent),
                  ),
                  const SizedBox(width: 8),
                  _buildUnitTile(
                    context,
                    title: '管道千分比 (‰)',
                    value: '${EngineeringMath.formatSigned(permille)}‰',
                    selected: ctrl.slopeUnit == SlopeUnit.permille,
                    onTap: () => ctrl.setSlopeUnit(SlopeUnit.permille),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 仿真阻尼液位气泡 + 斜坡可视化画布
        Container(
          height: 145,
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: CustomPaint(
            painter: SingleAxisSlopePainter(pitchDeg: pitch, palette: p),
          ),
        ),
      ],
    );
  }

  Widget _buildDualAxisView(
    BuildContext context,
    double pitch,
    double roll,
    double pct,
    double permille,
  ) {
    final p = context.palette;
    final robotPitch = double.tryParse(_imuPitchCtrl.text.trim()) ?? 0.0;
    final robotRoll = double.tryParse(_imuRollCtrl.text.trim()) ?? 0.0;
    final maxImuErr = (pitch - robotPitch).abs() > (roll - robotRoll).abs()
        ? (pitch - robotPitch).abs()
        : (roll - robotRoll).abs();
    final imuPass = maxImuErr <= 0.5;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 156,
                height: 156,
                child: CustomPaint(
                  painter: DualAxisBubblePainter(pitchDeg: pitch, rollDeg: roll, palette: p),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    _buildAxisBox(
                      context,
                      label: '俯仰 Pitch (前后爬坡)',
                      value: '${EngineeringMath.formatSigned(pitch)}°',
                      sub: '${EngineeringMath.formatSigned(pct)}% | ${EngineeringMath.formatSigned(permille)}‰',
                      valueColor: p.accent,
                    ),
                    const SizedBox(height: 10),
                    _buildAxisBox(
                      context,
                      label: '横滚 Roll (左右侧倾)',
                      value: '${EngineeringMath.formatSigned(roll)}°',
                      sub: roll.abs() > 15 ? '侧倾角较大注意防翻' : '车体侧倾监控中',
                      valueColor: p.amber,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 车载 IMU 误差快速比对卡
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
                  Text('车载 IMU 精度对标', style: TextStyle(color: p.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: imuPass ? p.passBg : p.failBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '最大偏差 Δ ${maxImuErr.toStringAsFixed(1)}° ${imuPass ? 'PASS' : 'FAIL'}',
                      style: TextStyle(
                        color: imuPass ? p.passText : p.failText,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _imuPitchCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: '上位机 Pitch (°)',
                        isDense: true,
                        filled: true,
                        fillColor: p.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _imuRollCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: '上位机 Roll (°)',
                        isDense: true,
                        filled: true,
                        fillColor: p.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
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

  Widget _buildAxisBox(
    BuildContext context, {
    required String label,
    required String value,
    required String sub,
    required Color valueColor,
  }) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: p.textMuted, fontSize: 11)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 11,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitTile(
    BuildContext context, {
    required String title,
    required String value,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : p.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? p.accent : p.border),
          ),
          child: Column(
            children: [
              Text(title, style: TextStyle(color: p.textMuted, fontSize: 11), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  color: selected ? p.accent : p.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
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
