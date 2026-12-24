import 'package:shared_preferences/shared_preferences.dart';

import '../models/measurement_models.dart';

/// 纯离线本地校准参数持久化服务
/// 保存：1. 银行卡 85.60mm 校准后的屏幕 DPI 系数；2. 180° 正反对消后的镜头凸起零偏补偿
class CalibrationStorageService {
  static const String _keyLogicalPxPerMm = 'calib_logical_px_per_mm';
  static const String _keyLensPitchOffset = 'calib_lens_pitch_offset';
  static const String _keyLensRollOffset = 'calib_lens_roll_offset';

  /// 从本地加载已保存的校准参数
  Future<CalibrationParams> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return CalibrationParams(
        logicalPxPerMm: prefs.getDouble(_keyLogicalPxPerMm) ?? 6.30,
        lensPitchOffsetDeg: prefs.getDouble(_keyLensPitchOffset) ?? 0.0,
        lensRollOffsetDeg: prefs.getDouble(_keyLensRollOffset) ?? 0.0,
      );
    } catch (_) {
      return const CalibrationParams();
    }
  }

  /// 保存更新后的校准参数到本地
  Future<void> save(CalibrationParams params) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyLogicalPxPerMm, params.logicalPxPerMm);
      await prefs.setDouble(_keyLensPitchOffset, params.lensPitchOffsetDeg);
      await prefs.setDouble(_keyLensRollOffset, params.lensRollOffsetDeg);
    } catch (_) {
      // 忽略持久化异常，避免影响现场离线测量
    }
  }
}
