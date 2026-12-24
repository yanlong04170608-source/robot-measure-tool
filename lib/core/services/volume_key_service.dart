import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 跨平台物理音量键盲操锁定服务
/// 与 Android MainActivity.kt 和 iOS AppDelegate.swift 通过 MethodChannel 联动：
/// 当现场测试人员戴手套或单手伸入管道口按音量+/-键时，触发 HOLD 锁定并伴随强震动反馈
class VolumeKeyService {
  static const MethodChannel _channel = MethodChannel('com.robottool.measure/volume_key');

  VoidCallback? _onVolumePressed;

  /// 初始化物理音量键监听回调
  void init({required VoidCallback onVolumePressed}) {
    _onVolumePressed = onVolumePressed;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onVolumeKeyPressed') {
        // 触发系统级强触觉反馈，让盲操人员明确感知已锁定
        await HapticFeedback.heavyImpact();
        _onVolumePressed?.call();
      }
    });
    setInterceptEnabled(true);
  }

  /// 动态开启或关闭音量键拦截
  Future<void> setInterceptEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod('setInterceptEnabled', {'enabled': enabled});
    } on MissingPluginException {
      // 在桌面预览或未集成原生通道环境下静默兼容
    } catch (_) {}
  }

  void dispose() {
    _onVolumePressed = null;
    _channel.setMethodCallHandler(null);
  }
}
