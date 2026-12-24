import 'dart:math' as math;

import '../models/measurement_models.dart';

/// 管道检测机器人与轨道巡检机器人核心工程算法工具类
/// 所有方法均为纯函数，具备入参防除零与极值保护，便于 100% 单元测试覆盖
class EngineeringMath {
  /// 强铁磁干扰告警阈值（地球正常地磁场约 25 ~ 65 μT，超过 85 μT 视为钢轨/电机强磁畸变）
  static const double magneticInterferenceThresholdUt = 85.0;

  /// 标准银行卡物理宽度（ISO/IEC 7810 ID-1 规范，单位：mm）
  static const double standardBankCardWidthMm = 85.60;

  /// 将倾斜角度（°）换算为百分比坡度（%）：tan(θ) * 100
  /// 为防止 ±90° 出现正切无穷大，角度内部安全钳位至 [-85°, +85°]
  static double degToPercent(double deg) {
    final clamped = deg.clamp(-85.0, 85.0);
    return math.tan(clamped * math.pi / 180.0) * 100.0;
  }

  /// 将倾斜角度（°）换算为市政排水管道常用千分比坡度（‰）：tan(θ) * 1000
  static double degToPermille(double deg) {
    final clamped = deg.clamp(-85.0, 85.0);
    return math.tan(clamped * math.pi / 180.0) * 1000.0;
  }

  /// 手机镜头凸起 180° 正反对消零偏算法
  /// 在同一大致水平桌面先正向平放测得 [thetaForward]，再水平旋转 180° 测得 [thetaReversed]：
  /// - 桌面真实倾角 = (thetaForward - thetaReversed) / 2
  /// - 手机背部固有机械零偏 = (thetaForward + thetaReversed) / 2
  static double calcLensOffset180(double thetaForward, double thetaReversed) {
    return (thetaForward + thetaReversed) / 2.0;
  }

  /// 弯轨曲率半径速算公式：R = L² / (8h) + h / 2
  /// [chordMm] 弧形轨道弦长 L（mm），[sagittaMm] 弦中点拱高 h（mm）
  /// 入参不合法（≤ 0 或非有限数）时返回 null
  static double? calcCurveRadiusMm({
    required double chordMm,
    required double sagittaMm,
  }) {
    if (!chordMm.isFinite || !sagittaMm.isFinite || chordMm <= 0 || sagittaMm <= 0) {
      return null;
    }
    return (chordMm * chordMm) / (8.0 * sagittaMm) + (sagittaMm / 2.0);
  }

  /// 编码器计米相对误差核算公式：E = (D_robot - D_real) / D_real * 100%
  /// [realDistanceM] 真实标定基准距离（m），[robotDistanceM] 机器人上位机显示计米值（m）
  static double? calcOdometerErrorPercent({
    required double realDistanceM,
    required double robotDistanceM,
  }) {
    if (!realDistanceM.isFinite || !robotDistanceM.isFinite || realDistanceM <= 0) {
      return null;
    }
    return ((robotDistanceM - realDistanceM) / realDistanceM) * 100.0;
  }

  /// 相对偏转角度归一化
  /// [multiTurn] 为 false 时映射至 (-180°, +180°]；为 true 时保留连续多圈累计偏转角
  static double normalizeRelativeYaw(double deltaDeg, {bool multiTurn = false}) {
    if (multiTurn) return deltaDeg;
    double wrapped = ((deltaDeg + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;
    if (wrapped <= -180.0) wrapped += 360.0;
    return wrapped;
  }

  /// 绝对方位角归一化至 [0°, 360°)
  static double normalizeAzimuth(double deg) {
    return ((deg % 360.0) + 360.0) % 360.0;
  }

  /// 根据三点坐标（顶点 O 与两条射线端点 A、B）计算夹角（0° ~ 180°）
  static double calcVertexAngleDeg({
    required double ox,
    required double oy,
    required double ax,
    required double ay,
    required double bx,
    required double by,
  }) {
    final v1x = ax - ox;
    final v1y = ay - oy;
    final v2x = bx - ox;
    final v2y = by - oy;
    final mag1 = math.sqrt(v1x * v1x + v1y * v1y);
    final mag2 = math.sqrt(v2x * v2x + v2y * v2y);
    if (mag1 < 1e-6 || mag2 < 1e-6) return 0.0;
    final cosVal = ((v1x * v2x + v1y * v2y) / (mag1 * mag2)).clamp(-1.0, 1.0);
    return math.acos(cosVal) * 180.0 / math.pi;
  }

  /// 计算三轴合磁场模长（μT）
  static double calcMagneticMagnitude(double mx, double my, double mz) {
    return math.sqrt(mx * mx + my * my + mz * mz);
  }

  /// 将方位角（0° ~ 360°）转换为中文八方位标签
  static String azimuthToDirectionLabel(double deg) {
    const labels = ['正北 N', '东北 NE', '正东 E', '东南 SE', '正南 S', '西南 SW', '正西 W', '西北 NW'];
    final normalized = normalizeAzimuth(deg);
    final index = (normalized / 45.0).round() % 8;
    return labels[index];
  }

  /// 公差上下限判定（PASS / FAIL）
  static ToleranceResult? evaluateTolerance({
    required double value,
    required ToleranceConfig config,
    required String unit,
  }) {
    if (!config.enabled) return null;
    final low = math.min(config.minVal, config.maxVal);
    final high = math.max(config.minVal, config.maxVal);
    final isPass = value >= low && value <= high;
    final delta = isPass ? 0.0 : (value < low ? value - low : value - high);
    return ToleranceResult(
      isPass: isPass,
      minVal: low,
      maxVal: high,
      delta: delta,
      unit: unit,
    );
  }

  /// 格式化带正负号的工程数值字符串（如 +12.4 / -2.1 / 0.0）
  static String formatSigned(double value, {int decimals = 1}) {
    if (value.abs() < math.pow(10, -(decimals + 1))) {
      return 0.0.toStringAsFixed(decimals);
    }
    final sign = value > 0 ? '+' : '-';
    return '$sign${value.abs().toStringAsFixed(decimals)}';
  }
}
