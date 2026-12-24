package com.robottool.measure

import android.view.KeyEvent
import com.google.ar.core.ArCoreApk
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Android 主 Activity
 * 职责：
 * 1. 拦截物理音量键（音量+ / 音量-），通过 MethodChannel 通知 Flutter 执行盲操锁定 (HOLD)，并屏蔽系统音量条弹出；
 * 2. 提供 ARCore 硬件能力检测通道，供首版 AR 实景测距模块判断是否启用真机空间建图或平滑降级。
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val VOLUME_CHANNEL = "com.robottool.measure/volume_key"
        private const val AR_CHANNEL = "com.robottool.measure/ar_bridge"
    }

    private var volumeChannel: MethodChannel? = null
    private var interceptVolumeKeys: Boolean = true

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 注册物理音量键盲操桥接通道
        volumeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOLUME_CHANNEL)
        volumeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setInterceptEnabled" -> {
                    interceptVolumeKeys = call.argument<Boolean>("enabled") ?: true
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // 注册 ARCore 硬件可用性检测通道
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AR_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkArAvailability" -> {
                        try {
                            val availability = ArCoreApk.getInstance().checkAvailability(this)
                            val isSupported = availability.isSupported
                            result.success(
                                mapOf(
                                    "supported" to isSupported,
                                    "engine" to "ARCore",
                                    "status" to availability.name
                                )
                            )
                        } catch (e: Exception) {
                            result.success(
                                mapOf(
                                    "supported" to false,
                                    "engine" to "ARCore",
                                    "status" to "ERROR: ${e.message}"
                                )
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * 拦截物理音量键按下事件，触发盲操 HOLD 锁定/解锁
     */
    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (interceptVolumeKeys && (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)) {
            val keyName = if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "volume_up" else "volume_down"
            volumeChannel?.invokeMethod("onVolumeKeyPressed", mapOf("key" to keyName))
            // 返回 true 消耗事件，避免系统弹出音量调节浮窗遮挡仪表盘
            return true
        }
        return super.onKeyDown(keyCode, event)
    }
}
