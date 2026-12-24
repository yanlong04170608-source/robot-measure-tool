import 'package:flutter_test/flutter_test.dart';
import 'package:robot_measure_tool/core/models/measurement_models.dart';
import 'package:robot_measure_tool/core/utils/engineering_math.dart';

/// 管道检测机器人 & 轨道巡检机器人核心工程算法单元测试套件
void main() {
  group('坡度工程单位换算测试', () {
    test('45° 精确对应 100% 坡度与 1000‰ 千分比坡度', () {
      expect(EngineeringMath.degToPercent(45.0), closeTo(100.0, 0.01));
      expect(EngineeringMath.degToPermille(45.0), closeTo(1000.0, 0.1));
    });

    test('市政排水管道典型 5‰ 坡度（约 0.286°）换算精度校验', () {
      expect(EngineeringMath.degToPermille(0.28647), closeTo(5.0, 0.05));
    });

    test('±90° 极值安全钳位，防止 tan 正切溢出为无穷大', () {
      expect(EngineeringMath.degToPercent(90.0).isFinite, isTrue);
      expect(EngineeringMath.degToPermille(-90.0).isFinite, isTrue);
    });
  });

  group('手机镜头凸起 180° 正反对消校准算法测试', () {
    test('桌面真坡度 +2.0°、镜头固有机械偏角 +1.5° 时可精确提取 +1.5° 零偏', () {
      // 正向平放：+2.0 + 1.5 = +3.5°；水平旋转 180°：-2.0 + 1.5 = -0.5°
      final offset = EngineeringMath.calcLensOffset180(3.5, -0.5);
      expect(offset, closeTo(1.5, 1e-6));
    });
  });

  group('弯轨曲率半径速算与计米误差测试', () {
    test('弦长 1000mm、拱高 120mm 时，曲率半径 R ≈ 1101.67mm', () {
      final r = EngineeringMath.calcCurveRadiusMm(chordMm: 1000, sagittaMm: 120);
      expect(r, isNotNull);
      expect(r!, closeTo(1101.67, 0.05));
    });

    test('弦长或拱高 ≤ 0 时安全返回 null 防止除零崩溃', () {
      expect(EngineeringMath.calcCurveRadiusMm(chordMm: 1000, sagittaMm: 0), isNull);
      expect(EngineeringMath.calcCurveRadiusMm(chordMm: -50, sagittaMm: 20), isNull);
    });

    test('10m 标定距离下机器人计米 10.08m，相对误差为 +0.80%', () {
      final err = EngineeringMath.calcOdometerErrorPercent(
        realDistanceM: 10.0,
        robotDistanceM: 10.08,
      );
      expect(err, isNotNull);
      expect(err!, closeTo(0.80, 1e-6));
      expect(
        EngineeringMath.calcOdometerErrorPercent(realDistanceM: 0, robotDistanceM: 10),
        isNull,
      );
    });
  });

  group('偏转角度归一化、实景三点夹角与公差判定测试', () {
    test('相对偏转角在单圈模式 (-180°, +180°] 与多圈模式行为正确', () {
      expect(EngineeringMath.normalizeRelativeYaw(200.0, multiTurn: false), closeTo(-160.0, 1e-6));
      expect(EngineeringMath.normalizeRelativeYaw(200.0, multiTurn: true), closeTo(200.0, 1e-6));
      expect(EngineeringMath.normalizeRelativeYaw(-180.0, multiTurn: false), closeTo(180.0, 1e-6));
    });

    test('三点坐标计算直角 90° 与 45° 弯头折角精确无误', () {
      final deg90 = EngineeringMath.calcVertexAngleDeg(
        ox: 0,
        oy: 0,
        ax: 10,
        ay: 0,
        bx: 0,
        by: 10,
      );
      final deg45 = EngineeringMath.calcVertexAngleDeg(
        ox: 0,
        oy: 0,
        ax: 10,
        ay: 0,
        bx: 10,
        by: 10,
      );
      expect(deg90, closeTo(90.0, 1e-6));
      expect(deg45, closeTo(45.0, 1e-6));
    });

    test('公差区间判定 PASS / FAIL 与超差偏移量准确', () {
      const cfg = ToleranceConfig(enabled: true, minVal: 4.0, maxVal: 6.0);
      final passRes = EngineeringMath.evaluateTolerance(value: 5.0, config: cfg, unit: '‰');
      expect(passRes!.isPass, isTrue);
      expect(passRes.delta, 0.0);

      final failRes = EngineeringMath.evaluateTolerance(value: 7.2, config: cfg, unit: '‰');
      expect(failRes!.isPass, isFalse);
      expect(failRes.delta, closeTo(1.2, 1e-6));
    });
  });
}
