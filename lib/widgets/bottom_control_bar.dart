import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/models/measurement_models.dart';
import '../core/theme/app_theme.dart';
import '../state/app_controller.dart';

/// 底部统一盲操锁定与水印拍照操控条
/// 左：HOLD 锁定（与物理音量键联动）
/// 中：主圆形快门键（一键合成工程水印照片直接保存至手机系统相册）
/// 右：本次会话已拍水印缩略图预览入口
class BottomControlBar extends StatelessWidget {
  final AppController controller;

  const BottomControlBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final photos = controller.savedPhotos;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.border, width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 左侧：HOLD 锁定按钮（戴手套大触控面积）
          SizedBox(
            width: 112,
            height: 44,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                backgroundColor: controller.isHold ? p.amber.withAlpha(40) : p.surfaceElevated,
                side: BorderSide(color: controller.isHold ? p.amber : p.border, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => controller.toggleHold(),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: controller.isHold ? p.amber : p.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    controller.isHold ? '已锁定' : 'HOLD',
                    style: TextStyle(
                      color: controller.isHold ? p.amber : p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 中间：圆形工程水印快门键
          GestureDetector(
            onTap: controller.isCapturingWatermark ? null : () => controller.captureAndSaveWatermarkPhoto(),
            child: Container(
              width: 60,
              height: 60,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [p.accent, const Color(0xFF38BDF8)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: p.accent.withAlpha(90),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFF0B1017), width: 2),
                ),
                child: controller.isCapturingWatermark
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF0B1017)),
                      )
                    : const Icon(Icons.camera_alt_rounded, color: Color(0xFF0B1017), size: 26),
              ),
            ),
          ),

          // 右侧：本次会话相册水印预览入口
          InkWell(
            onTap: () => _showSessionGallerySheet(context, photos),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 112,
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('相册', style: TextStyle(color: p.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                      Text(
                        '${photos.length} 张',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 32,
                    height: 32,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.border),
                    ),
                    child: photos.isEmpty
                        ? Center(child: Text('空', style: TextStyle(color: p.textMuted, fontSize: 12)))
                        : Image.memory(photos.first.pngBytes, fit: BoxFit.cover),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 展示本次会话已写入系统相册的工程水印照片列表
  Future<void> _showSessionGallerySheet(
    BuildContext context,
    List<SavedWatermarkPhoto> photos,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final p = ctx.palette;
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          expand: false,
          builder: (ctx, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '已存系统相册水印照片（${photos.length} 张）',
                        style: TextStyle(color: p.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(Icons.close, color: p.textMuted),
                      ),
                    ],
                  ),
                  Expanded(
                    child: photos.isEmpty
                        ? Center(
                            child: Text(
                              '点击底部圆形快门键即可拍摄工程水印照片并自动保存至手机相册',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: p.textMuted, fontSize: 13),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            itemCount: photos.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (_, idx) {
                              final item = photos[idx];
                              return Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: p.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${item.title} · ${item.valueText}',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (item.isPass != null)
                                          Text(
                                            item.isPass! ? 'PASS' : 'FAIL',
                                            style: TextStyle(
                                              color: item.isPass! ? p.passText : p.failText,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.memory(item.pngBytes, fit: BoxFit.contain),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
