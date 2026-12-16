import 'package:flutter/painting.dart';

/// 普通模式的 Flutter 图片内存缓存默认上限（与引擎默认值一致）。
const int normalImageCacheBytes = 100 * 1024 * 1024;

/// 低性能模式收紧后的图片内存缓存上限，避免 2GB 设备被缩略图缓存挤压。
const int lowPerformanceImageCacheBytes = 32 * 1024 * 1024;

/// 按当前性能模式调整 Flutter 全局 imageCache 上限。
///
/// 需在 WidgetsBinding 初始化后调用；测试等无绑定环境直接忽略。
void applyImageCachePolicy(bool lowPerformanceMode) {
  try {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSizeBytes = lowPerformanceMode
        ? lowPerformanceImageCacheBytes
        : normalImageCacheBytes;
    cache.maximumSize = lowPerformanceMode ? 120 : 1000;
  } catch (_) {}
}
