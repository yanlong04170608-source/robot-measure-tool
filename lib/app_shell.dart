import 'package:flutter/material.dart';

import 'core/models/measurement_models.dart';
import 'core/theme/app_theme.dart';
import 'features/angle/angle_page.dart';
import 'features/length/length_page.dart';
import 'features/slope/slope_page.dart';
import 'state/app_controller.dart';
import 'widgets/bottom_control_bar.dart';
import 'widgets/calibration_dialogs.dart';
import 'widgets/tolerance_banner.dart';

/// 应用主界面框架
/// 组成：
/// 1. 顶部工程状态栏（传感器健康指示灯 + 模块名 + 公差/校准/日夜主题切换）；
/// 2. 全局公差 PASS / FAIL 横幅；
/// 3. 三大核心测量模块（IndexedStack 保活切换，不丢失已输入的标定数据）；
/// 4. 底部统一盲操 HOLD + 圆形水印快门 + 相册缩略图操控条；
/// 5. 底部三大核心功能 Tab 导航栏。
class AppShell extends StatefulWidget {
  final AppController controller;

  const AppShell({super.key, required this.controller});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  void initState() {
    super.initState();
    widget.controller.onFeedbackMessage = _showSnackToast;
  }

  @override
  void dispose() {
    widget.controller.onFeedbackMessage = null;
    super.dispose();
  }

  void _showSnackToast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1900),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ctrl = widget.controller;
    final snapshot = ctrl.buildCurrentSnapshot();
    final eff = ctrl.effectiveReading;

    Color statusDotColor = p.passText;
    String statusSubText = eff.isStable ? '滤波已稳定 · 抖动 ≤ ±0.05°' : '实时采集中 · 互补滤波运行';
    if (ctrl.isHold) {
      statusDotColor = p.amber;
      statusSubText = '读数已锁定（按物理音量键或 HOLD 解锁）';
    } else if (ctrl.currentTab == MainModuleTab.angle &&
        ctrl.angleSubMode == AngleSubMode.compass &&
        ctrl.isMagneticInterference) {
      statusDotColor = p.failText;
      statusSubText = '强磁告警 ${eff.magMicroTesla.round()} μT · 建议切抗磁';
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Container(
          decoration: ctrl.isHold
              ? BoxDecoration(
                  border: Border.all(color: p.amber, width: 3),
                )
              : null,
          child: Column(
            children: [
              // 1. 顶部工程仪表顶栏
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: p.surface,
                  border: Border(bottom: BorderSide(color: p.border, width: 1)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: statusDotColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            snapshot.moduleTitle,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            statusSubText,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    _buildTopActionBtn(
                      context,
                      label: '公差',
                      highlighted: ctrl.toleranceConfig.enabled,
                      onTap: () => showToleranceSettingsSheet(context, ctrl),
                    ),
                    const SizedBox(width: 6),
                    _buildTopActionBtn(
                      context,
                      label: '校准',
                      highlighted: false,
                      onTap: () => showCalibrationDialog(context, ctrl),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: ctrl.isDarkMode ? '切换户外强光主题' : '切换管廊暗光主题',
                      onPressed: ctrl.toggleThemeMode,
                      style: IconButton.styleFrom(
                        backgroundColor: p.surfaceElevated,
                        side: BorderSide(color: p.border),
                        minimumSize: const Size(36, 34),
                        padding: EdgeInsets.zero,
                      ),
                      icon: Icon(
                        ctrl.isDarkMode ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                        color: p.textPrimary,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. 全局公差 PASS / FAIL 横幅
              ToleranceBanner(result: ctrl.currentToleranceResult),

              // 3. 三大核心测量模块主体（IndexedStack 保活）
              Expanded(
                child: IndexedStack(
                  index: ctrl.currentTab.index,
                  children: [
                    LengthPage(controller: ctrl),
                    AnglePage(controller: ctrl),
                    SlopePage(controller: ctrl),
                  ],
                ),
              ),

              // 4. 统一底部盲操锁定与水印拍照操控条
              BottomControlBar(controller: ctrl),

              // 5. 底部三大模块导航栏
              Container(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                decoration: BoxDecoration(
                  color: p.surface,
                  border: Border(top: BorderSide(color: p.border, width: 1)),
                ),
                child: Row(
                  children: [
                    _buildMainNavItem(
                      context,
                      tab: MainModuleTab.length,
                      icon: Icons.straighten_rounded,
                      label: '长度测量',
                    ),
                    _buildMainNavItem(
                      context,
                      tab: MainModuleTab.angle,
                      icon: Icons.explore_outlined,
                      label: '偏转角度',
                    ),
                    _buildMainNavItem(
                      context,
                      tab: MainModuleTab.slope,
                      icon: Icons.signal_cellular_alt_rounded,
                      label: '倾斜坡度',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopActionBtn(
    BuildContext context, {
    required String label,
    required bool highlighted,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlighted ? p.accentSoft : p.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: highlighted ? p.accent : p.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: highlighted ? p.accent : p.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildMainNavItem(
    BuildContext context, {
    required MainModuleTab tab,
    required IconData icon,
    required String label,
  }) {
    final p = context.palette;
    final selected = widget.controller.currentTab == tab;
    return Expanded(
      child: InkWell(
        onTap: () => widget.controller.setMainTab(tab),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? p.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: selected ? p.accent : p.textMuted, size: 22),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: selected ? p.accent : p.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
