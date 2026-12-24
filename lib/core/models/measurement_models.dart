import 'dart:typed_data';

/// 三大核心功能模块枚举
enum MainModuleTab {
  length, // 长度测量
  angle,  // 偏转角度
  slope,  // 倾斜坡度
}

/// 长度测量子模式
enum LengthSubMode {
  caliper,    // 屏幕游标卡尺
  photoScale, // 拍照参照比例尺（暗光管道专用）
  arMeasure,  // AR 实景空间测距（首版集成）
  calculator, // 弯轨曲率半径 & 计米误差换算
}

/// 偏转角度子模式
enum AngleSubMode {
  gyroAntiMag, // 抗磁相对偏转（纯陀螺仪积分）
  camProtract, // 摄像头实景分划板量角器
  compass,     // 地磁绝对方位指南针（带强磁告警）
}

/// 倾斜坡度视图模式
enum SlopeSubMode {
  singleAxis, // 侧立贴靠单轴测坡
  dualAxis,   // 平放双轴姿态（Pitch + Roll + IMU 对标）
}

/// 坡度工程显示单位
enum SlopeUnit {
  degree,   // 角度 °
  percent,  // 百分比坡度 %
  permille, // 市政管道千分比坡度 ‰
}

/// 传感器实时融合读数模型
class SensorReading {
  final double pitchDeg;      // 俯仰角（度）
  final double rollDeg;       // 横滚角（度）
  final double gyroYawDeg;    // 纯陀螺仪积分航向角（抗磁，度）
  final double compassDeg;    // 倾角补偿地磁方位角（0~360°）
  final double magMicroTesla; // 环境合磁场强度（μT）
  final bool isStable;        // 读数静态稳定标志

  const SensorReading({
    required this.pitchDeg,
    required this.rollDeg,
    required this.gyroYawDeg,
    required this.compassDeg,
    required this.magMicroTesla,
    required this.isStable,
  });

  static const SensorReading zero = SensorReading(
    pitchDeg: 0,
    rollDeg: 0,
    gyroYawDeg: 0,
    compassDeg: 0,
    magMicroTesla: 48,
    isStable: true,
  );
}

/// 公差判定上下限配置
class ToleranceConfig {
  final bool enabled;
  final double minVal;
  final double maxVal;

  const ToleranceConfig({
    this.enabled = false,
    this.minVal = 15.0,
    this.maxVal = 45.0,
  });

  ToleranceConfig copyWith({
    bool? enabled,
    double? minVal,
    double? maxVal,
  }) {
    return ToleranceConfig(
      enabled: enabled ?? this.enabled,
      minVal: minVal ?? this.minVal,
      maxVal: maxVal ?? this.maxVal,
    );
  }
}

/// 公差判定结果模型
class ToleranceResult {
  final bool isPass;
  final double minVal;
  final double maxVal;
  final double delta; // 超差偏移量，达标时为 0
  final String unit;

  const ToleranceResult({
    required this.isPass,
    required this.minVal,
    required this.maxVal,
    required this.delta,
    required this.unit,
  });
}

/// 当前正在测量的标准化数据快照（用于全局公差横幅及现场水印合成）
class MeasurementSnapshot {
  final String moduleTitle;
  final String primaryText;
  final String subText;
  final String extraNote;
  final double numericValue;
  final String unit;

  const MeasurementSnapshot({
    required this.moduleTitle,
    required this.primaryText,
    required this.subText,
    required this.extraNote,
    required this.numericValue,
    required this.unit,
  });
}

/// 本地持久化校准参数
class CalibrationParams {
  /// 屏幕游标卡尺校准后的每毫米逻辑像素系数（默认值按常见 440ppi / 3.0 dpr 估算）
  final double logicalPxPerMm;

  /// 手机后置镜头凸起导致的 180° 机械零偏补偿角（Pitch / Roll）
  final double lensPitchOffsetDeg;
  final double lensRollOffsetDeg;

  const CalibrationParams({
    this.logicalPxPerMm = 6.30,
    this.lensPitchOffsetDeg = 0.0,
    this.lensRollOffsetDeg = 0.0,
  });

  CalibrationParams copyWith({
    double? logicalPxPerMm,
    double? lensPitchOffsetDeg,
    double? lensRollOffsetDeg,
  }) {
    return CalibrationParams(
      logicalPxPerMm: logicalPxPerMm ?? this.logicalPxPerMm,
      lensPitchOffsetDeg: lensPitchOffsetDeg ?? this.lensPitchOffsetDeg,
      lensRollOffsetDeg: lensRollOffsetDeg ?? this.lensRollOffsetDeg,
    );
  }
}

/// 本次会话已保存至系统相册的水印照片摘要（仅用于轻量相册预览）
class SavedWatermarkPhoto {
  final String id;
  final String title;
  final String valueText;
  final DateTime capturedAt;
  final Uint8List pngBytes;
  final bool? isPass;

  const SavedWatermarkPhoto({
    required this.id,
    required this.title,
    required this.valueText,
    required this.capturedAt,
    required this.pngBytes,
    this.isPass,
  });
}
