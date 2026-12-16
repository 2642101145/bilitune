import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';

/// Renders a cover for content (rounded-square) or a creator (circle).
///
/// When [url] is null (M0 mock data) it paints a deterministic gradient seeded
/// by [gradientSeed] with a faint type glyph, so placeholders look intentional.
/// When a URL is present it loads via [CachedNetworkImage] (the path used once
/// real Bilibili covers are wired in, M4).
class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    this.url,
    required this.gradientSeed,
    this.shape = CoverShape.square,
    this.radius = 4,
  });

  final String? url;
  final int gradientSeed;
  final CoverShape shape;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isCircle = shape == CoverShape.circle;
    final borderRadius = isCircle ? null : BorderRadius.circular(radius);

    Widget content = url == null
        ? _Placeholder(seed: gradientSeed, isCircle: isCircle)
        : LayoutBuilder(
            builder: (context, constraints) {
              // 不设解码尺寸时 CachedNetworkImage 会按封面原图分辨率解码，
              // B 站原图动辄 1080p+，40dp 的列表缩略图也会占数 MB 原生内存；
              // 2GB 设备打开几十首不重复封面的歌单会被系统 lowmemorykiller 杀掉。
              // 只按显示框最大边 × DPR × 2 限制解码宽度：ResizeImage 保持原图
              // 比例（只传宽不传高避免拉伸），2 倍宽度足够 16:9 / 1:1 封面裁切。
              final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
              final width = constraints.hasBoundedWidth
                  ? constraints.maxWidth
                  : 0.0;
              final height = constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : 0.0;
              final maxSide = math.max(width, height);
              int? memCacheWidth;
              if (maxSide.isFinite && maxSide > 0) {
                final target = (maxSide * dpr * 2).ceil();
                memCacheWidth = math.min(2048, math.max(64, target));
              }
              return CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: memCacheWidth,
                placeholder: (_, _) =>
                    _Placeholder(seed: gradientSeed, isCircle: isCircle),
                errorWidget: (_, _, _) =>
                    _Placeholder(seed: gradientSeed, isCircle: isCircle),
              );
            },
          );

    if (isCircle) {
      return ClipOval(child: content);
    }
    return ClipRRect(borderRadius: borderRadius!, child: content);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.seed, required this.isCircle});

  final int seed;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final hue = (seed * 47) % 360;
    final c1 = HSLColor.fromAHSL(1, hue.toDouble(), 0.50, 0.42).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 35) % 360, 0.55, 0.26).toColor();

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c1, c2],
        ),
      ),
      child: Center(
        child: Icon(
          isCircle ? Icons.person_rounded : Icons.music_note_rounded,
          color: context.colors.onBrand.withValues(alpha: 0.55),
          size: 28,
        ),
      ),
    );
  }
}
