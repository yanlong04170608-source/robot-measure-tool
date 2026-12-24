import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_shell.dart';
import 'core/theme/app_theme.dart';
import 'state/app_controller.dart';

/// 管道检测机器人 & 轨道巡检机器人硬件测试工具 APP 主入口
/// 特性：100% 纯离线可用、Android/iOS 双端共享一套 Dart 业务与自绘仪表代码
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 锁定竖屏，防止现场贴靠管道/轨道测量坡度时界面意外旋转
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  final controller = AppController();
  await controller.initialize();

  runApp(RobotMeasureApp(controller: controller));
}

class RobotMeasureApp extends StatefulWidget {
  final AppController controller;

  const RobotMeasureApp({super.key, required this.controller});

  @override
  State<RobotMeasureApp> createState() => _RobotMeasureAppState();
}

class _RobotMeasureAppState extends State<RobotMeasureApp> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        return MaterialApp(
          title: '机器人测仪',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.buildLightTheme(),
          darkTheme: AppTheme.buildDarkTheme(),
          themeMode: widget.controller.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: AppShell(controller: widget.controller),
        );
      },
    );
  }
}
