import Flutter
import UIKit
import AVFoundation
import ARKit

/// iOS 主代理入口
/// 职责：
/// 1. 监听系统输出音量变化以支持物理音量键盲操锁定 (HOLD)；
/// 2. 提供 ARKit 硬件能力检测通道，支持首版 AR 空间测距模块。
@main
@objc class AppDelegate: FlutterAppDelegate {
    private var volumeChannel: FlutterMethodChannel?
    private var volumeObservation: NSKeyValueObservation?
    private var interceptVolumeKeys: Bool = true

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)

        if let controller = window?.rootViewController as? FlutterViewController {
            let messenger = controller.binaryMessenger

            // 注册物理音量键盲操通道
            volumeChannel = FlutterMethodChannel(
                name: "com.robottool.measure/volume_key",
                binaryMessenger: messenger
            )
            volumeChannel?.setMethodCallHandler { [weak self] call, result in
                if call.method == "setInterceptEnabled" {
                    let args = call.arguments as? [String: Any]
                    self?.interceptVolumeKeys = args?["enabled"] as? Bool ?? true
                    result(true)
                } else {
                    result(FlutterMethodNotImplemented)
                }
            }
            setupVolumeObserver()

            // 注册 ARKit 能力检测通道
            let arChannel = FlutterMethodChannel(
                name: "com.robottool.measure/ar_bridge",
                binaryMessenger: messenger
            )
            arChannel.setMethodCallHandler { call, result in
                if call.method == "checkArAvailability" {
                    let supported = ARWorldTrackingConfiguration.isSupported
                    result([
                        "supported": supported,
                        "engine": "ARKit",
                        "status": supported ? "SUPPORTED" : "UNSUPPORTED_DEVICE"
                    ])
                } else {
                    result(FlutterMethodNotImplemented)
                }
            }
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    /// 监听 AVAudioSession outputVolume 变化触发盲操锁定
    private func setupVolumeObserver() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }

        volumeObservation = session.observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
            guard let self = self, self.interceptVolumeKeys else { return }
            let oldVal = change.oldValue ?? 0
            let newVal = change.newValue ?? 0
            let keyName = newVal >= oldVal ? "volume_up" : "volume_down"
            DispatchQueue.main.async {
                self.volumeChannel?.invokeMethod("onVolumeKeyPressed", arguments: ["key": keyName])
            }
        }
    }

    deinit {
        volumeObservation?.invalidate()
    }
}
