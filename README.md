# 机器人测仪（Robot Measure Tool）

面向**管道检测机器人（CCTV 爬行器）**与**轨道巡检机器人（挂轨/地面轨道）**硬件测试人员打造的 **Android & iOS 双端通用**便携式工程测量 APP（Flutter 3.x），**100% 纯离线运行**，即开即测，一键合成工程水印照片保存至系统相册。

---

## 一、 V1.0 核心功能清单

1. **长度测量模块 (`lib/features/length/`)**
   - **屏幕精密游标卡尺**：支持 `mm / cm` 切换与**标准银行卡（53.98 mm 短边）屏幕 DPI 校准**，测量密封圈线径、轮轨间隙、裂缝宽度。
   - **暗光管道拍照参照比例尺**：支持闪光灯常亮补光与画面定格，通过拖动蓝/橙参照与目标线段，在暗光弱纹理管道内部精准推算管径与障碍物高度。
   - **AR 实景空间测距（首版集成）**：原生桥接检测 Android `ARCore` / iOS `ARKit` 硬件能力，支持空间多点折线连续打点测长；不支持 AR 的旧机型平滑提示并一键切换至拍照比例尺。
   - **机器人工程速算**：内置**弯轨曲率半径速算**（$R = \frac{L^2}{8h} + \frac{h}{2}$，自动评估最小过弯半径 PASS/FAIL）与**编码器计米相对误差校核**。

2. **偏转角度模块 (`lib/features/angle/`)**
   - **抗磁陀螺仪相对偏转**：屏蔽磁力计，采用纯陀螺仪角速度积分 + ZUPT 静态零速死区抑制温漂，在钢轨、铸铁管道与电机旁无惧磁干扰测量云台旋转角与直线跑偏角（支持 `±180°` / 连续多圈切换）。
   - **实景分划板量角器**：摄像头实时/冻结取景，拖拽三点（O / A / B）测量弯头与道岔折角（同显内角与外补角）。
   - **地磁绝对方位指南针**：倾角补偿电子罗盘 + 环境合磁场强度监测；当合磁场超过 `85 μT` 时触发**强铁磁干扰熔断告警**并提供一键切换抗磁模式。

3. **倾斜坡度模块 (`lib/features/slope/`)**
   - **侧立单轴测坡**：角度（`°`）、百分比坡度（`%`）、市政管道千分比坡度（`‰`）三单位同屏换算且点击可切换主读数；配套 60/120Hz 高刷阻尼液位气泡与倾角扇区画布。
   - **平放双轴姿态 + 车载 IMU 对标**：二维十字靶心同屏监控 `Pitch`（爬坡）与 `Roll`（侧倾），支持填入机器人上位机 IMU 读数一键比对最大偏差。
   - **极限爬坡峰值保持（Peak Hold）** & **任意斜面相对归零（Tare）** & **手机镜头凸起 `180°` 正反对消零偏校准**。

4. **全局硬件测试工程底座**
   - **物理音量键盲操锁定（HOLD）**：Android (`MainActivity.kt`) 与 iOS (`AppDelegate.swift`) 双端原生拦截物理音量键并触发强震动反馈，适配戴劳保手套单手盲测。
   - **公差上下限判定（PASS / FAIL）**：任意模块可设公差区间，达标绿灯、超差红灯。
   - **现场水印照片直存相册**：点击底部圆形快门键，离屏合成包含实测主副读数、PASS/FAIL 印章、基准说明与时间戳的高清 PNG 照片，调用 `Gal` 直接保存至手机系统相册 `RobotMeasureTool`。
   - **管廊暗光 / 户外强光双主题**：一键切换护眼深色荧光仪表与阳光白底高反差界面。

---

## 二、 目录结构说明

```text
robot_measure_tool/
├── pubspec.yaml                              # Flutter 依赖声明
├── android/app/
│   ├── build.gradle                          # minSdk 24, ARCore SDK 依赖
│   └── src/main/
│       ├── AndroidManifest.xml               # 相机、相册、高频传感器、ARCore 权限配置
│       └── kotlin/com/robottool/measure/
│           └── MainActivity.kt               # Android 音量键盲锁拦截 + ARCore 能力检测
├── ios/Runner/
│   ├── Info.plist                            # iOS 相机/相册/运动传感器中文权限文案 + 竖屏锁定
│   └── AppDelegate.swift                     # iOS 音量键监听 + ARKit 能力检测
├── lib/
│   ├── main.dart                             # 应用入口与双主题配置
│   ├── app_shell.dart                        # 主框架（顶栏/公差横幅/三模块保活/底栏）
│   ├── core/                                 # 主题、模型、工程算法、传感器融合、水印相册服务
│   ├── state/app_controller.dart             # 全局响应式状态控制器
│   ├── widgets/                              # 公差横幅弹窗、银行卡/180°校准向导、底部操控条
│   └── features/                             # length / angle / slope 三大模块页面与 CustomPainter
└── test/engineering_math_test.dart           # 核心工程算法单元测试
```

---

## 三、 云端一键自动打包 Android & iOS 安装包（推荐 · 零本机环境）

项目已内置 GitHub Actions 自动化打包流水线 [`.github/workflows/build_release.yml`](.github/workflows/build_release.yml)，无需在本机安装 Flutter / Android Studio 或准备 Mac，3 步即可直接下载成品安装包：

1. **创建仓库并上传代码**：在 GitHub 新建一个仓库（公开或私有均可），将本项目文件夹内所有文件（含 `.github` 目录）上传/推送至 `main` 分支。
2. **等待云端自动编译（约 5~8 分钟）**：打开仓库顶部的 **Actions** 页面，即可看到云端自动完成：
   - 静态分析与工程算法单元测试（`verify_and_test`）
   - Android 正式版打包（`build_android`）
   - macOS 云端机 iOS 编译封装（`build_ios`）
3. **直接下载双端安装包**：点击运行成功的 Workflow 记录，拉到底部 **Artifacts** 区域即可下载：
   - `robot-measure-tool-android-apk` → 解压得 **`robot_measure_tool_android_release.apk`**（安卓手机可直接安装）
   - `robot-measure-tool-ios-ipa` → 解压得 **`robot_measure_tool_ios_unsigned.ipa`**（未签名 iOS 包，可用爱思助手 / AltStore / Sideloadly 或公司企业证书重签后安装到 iPhone）

> 进阶提示：若后续打版本标签推送（如 `git tag v1.0.0 && git push origin v1.0.0`），流水线还会自动创建 GitHub Release 页面直接挂出双端安装包下载链接。

---

## 四、 本机手动编译与运行指南（可选）

### 1. 前置环境准备
- 安装 [Flutter SDK (>= 3.24, Dart >= 3.4)](https://docs.flutter.dev/get-started/install)
- Android 打包需安装 Android Studio / Android SDK（API 34）
- iOS 打包需在 macOS 下安装 Xcode 15+ 及 CocoaPods

### 2. 补齐原生平台构建脚手架（首次拉取后执行一次）
由于本工程聚焦于核心业务与定制原生代码（`MainActivity.kt` / `AppDelegate.swift` / 权限清单），在首次安装完 Flutter SDK 的开发机上，可在项目根目录运行以下命令自动补齐 Gradle Wrapper 与 Xcode `.xcodeproj` 壳文件（不会覆盖已编写的 `lib/` 与核心配置文件）：

```bash
flutter create --platforms=android,ios --org com.robottool --project-name robot_measure_tool .
flutter pub get
```

> 提示：若 `flutter create` 提示覆盖已有原生文件，请确保保留我们定制的 `MainActivity.kt`、`AppDelegate.swift`、`AndroidManifest.xml`、`Info.plist` 和 `android/app/build.gradle`。

### 3. 运行静态检查与单元测试

```bash
flutter analyze
flutter test
```

### 4. 真机调试与双端发版打包

```bash
# 连接 Android / iOS 真机直接运行（传感器与相机建议务必使用真机测试）
flutter run

# 打包 Android APK 安装包
flutter build apk --release

# 打包 iOS IPA 安装包（需在 macOS + Xcode 环境下执行）
flutter build ipa --release
```
