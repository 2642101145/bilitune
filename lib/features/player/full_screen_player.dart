import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import '../../shared/widgets/cover_image.dart';
import '../../shared/widgets/favorite_folder_dialogs.dart';
import '../../shared/widgets/play_button.dart';
import '../../shared/widgets/progress_bar.dart';
import 'immersive_player.dart';

/// Shanling M3X (Android 7.1) paints its status bar as an overlay and reports
/// `viewPadding.top == 0`, so the header buttons land underneath the bar and
/// cannot be tapped. Reserve explicit space when the reported inset is ~0.
const double _overlayStatusBarInset = 48;
const double _minReportedTopInset = 24;

class FullScreenPlayer extends ConsumerStatefulWidget {
  const FullScreenPlayer({super.key, this.embedded = false});

  /// 嵌入桌面/横屏右侧弹出面板时为 true：高度跟随父容器，关闭动作为收起面板。
  final bool embedded;

  @override
  ConsumerState<FullScreenPlayer> createState() => _FullScreenPlayerState();
}

class _FullScreenPlayerState extends ConsumerState<FullScreenPlayer> {
  // 歌词页位于播放页右侧：左滑切出歌词页，右滑返回播放页。
  final _pageController = PageController(initialPage: 0);

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openLyricsPage() {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      1,
      duration: AppDuration.normal,
      curve: Curves.easeOutCubic,
    );
  }

  void _openMainPage() {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      0,
      duration: AppDuration.normal,
      curve: Curves.easeOutCubic,
    );
  }

  void _close() {
    if (widget.embedded) {
      ref.read(nowPlayingOpenProvider.notifier).toggle();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _openQueueSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => const _QueueSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final track = ref.watch(playbackProvider.select((state) => state.track));
    final media = MediaQuery.of(context);
    final reportedTop = media.viewPadding.top;
    final effectiveTop = widget.embedded || reportedTop >= _minReportedTopInset
        ? reportedTop
        : _overlayStatusBarInset;
    final topInset = widget.embedded
        ? AppSpacing.s3
        : effectiveTop + AppSpacing.s3;
    final topCompensation = widget.embedded ? 0.0 : effectiveTop - reportedTop;
    final bottomInset = widget.embedded
        ? AppSpacing.s3
        : media.padding.bottom + AppSpacing.s3;
    final hue = ((track?.gradientSeed ?? 0) * 47) % 360;
    final topColor = HSLColor.fromAHSL(1, hue.toDouble(), 0.45, 0.30).toColor();

    return GestureDetector(
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) > 200) _close();
      },
      child: Container(
        height: widget.embedded ? double.infinity : media.size.height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [topColor, colors.bgBase],
            stops: const [0.0, 0.55],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            final coverSize = math.min(
              width - AppSpacing.s12,
              math.max(
                height * (widget.embedded ? 0.34 : 0.40) - topCompensation,
                height * 0.24,
              ),
            );
            return PageView(
              controller: _pageController,
              children: [
                _buildMainPage(
                  context,
                  track: track,
                  topInset: topInset,
                  bottomInset: bottomInset,
                  coverSize: coverSize,
                ),
                _buildLyricsPage(
                  context,
                  track: track,
                  topInset: topInset,
                  bottomInset: bottomInset,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainPage(
    BuildContext context, {
    required Track? track,
    required double topInset,
    required double bottomInset,
    required double coverSize,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s6,
        topInset,
        AppSpacing.s6,
        bottomInset,
      ),
      child: Column(
        children: [
          _Header(
            onClose: _close,
            onImmersive: track == null
                ? null
                : () => showImmersivePlayer(context),
            onMore: track == null
                ? null
                : () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    constraints: const BoxConstraints(maxWidth: 480),
                    builder: (_) => _MoreMenuSheet(track: track),
                  ),
          ),
          const SizedBox(height: AppSpacing.s4),
          Flexible(
            fit: FlexFit.loose,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: coverSize,
                maxHeight: coverSize,
              ),
              child: AspectRatio(
                aspectRatio: 1,
                child: CoverImage(
                  url: track?.coverUrl,
                  gradientSeed: track?.gradientSeed ?? 0,
                  radius: AppRadius.lg,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s5),
          const _TrackTitleActions(),
          const SizedBox(height: AppSpacing.s4),
          Expanded(child: _LyricsPreview(onTap: _openLyricsPage)),
          const _FullScreenProgressControls(),
          const SizedBox(height: AppSpacing.s3),
          _FullScreenTransportControls(onQueue: _openQueueSheet),
        ],
      ),
    );
  }

  Widget _buildLyricsPage(
    BuildContext context, {
    required Track? track,
    required double topInset,
    required double bottomInset,
  }) {
    final colors = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.s5,
        topInset,
        AppSpacing.s5,
        bottomInset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                IconButton(
                  tooltip: '返回播放页',
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: colors.textPrimary,
                    size: 30,
                  ),
                  onPressed: _openMainPage,
                ),
                const Spacer(),
                const _PageIndicator(activePage: 1),
                const Spacer(),
                IconButton(
                  tooltip: '播放队列',
                  icon: Icon(
                    Icons.queue_music_rounded,
                    color: colors.textPrimary,
                  ),
                  onPressed: _openQueueSheet,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s3),
          Text(
            track?.title ?? '-',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleL.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.s1),
          Text(
            track?.artist ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.s3),
          const Expanded(child: _LyricsPaneHost()),
          const _LyricsProgressControls(),
        ],
      ),
    );
  }
}

class _MoreMenuSheet extends ConsumerWidget {
  const _MoreMenuSheet({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final settings = ref.watch(playbackSettingsProvider);
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final settingsNotifier = ref.read(playbackSettingsProvider.notifier);
    final downloadNotifier = ref.read(downloadQueueProvider.notifier);

    Future<void> pickQuality() async {
      final selected = await showDialog<AudioQualityPreference>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          backgroundColor: colors.bgElevated,
          title: Text(
            '播放音质',
            style: AppTypography.titleM.copyWith(color: colors.textPrimary),
          ),
          children: [
            for (final value in AudioQualityPreference.values)
              SimpleDialogOption(
                onPressed: () => Navigator.of(dialogContext).pop(value),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            value.label,
                            style: AppTypography.body.copyWith(
                              color: value == settings.audioQuality
                                  ? colors.brand
                                  : colors.textPrimary,
                            ),
                          ),
                          Text(
                            value.description,
                            style: AppTypography.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (value == settings.audioQuality)
                      Icon(Icons.check_rounded, color: colors.brand),
                  ],
                ),
              ),
          ],
        ),
      );
      if (selected == null || selected == settings.audioQuality) return;
      await settingsNotifier.setAudioQuality(selected);
      final playback = ref.read(playbackProvider);
      if (playback.track?.id == track.id) {
        await playbackNotifier.playTrack(track, queue: playback.queue);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已切换到${selected.label}，正在重新加载')),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
              decoration: BoxDecoration(
                color: colors.bgHighlight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s5),
              child: Text(
                '更多操作',
                style: AppTypography.titleM.copyWith(color: colors.textPrimary),
              ),
            ),
            const SizedBox(height: AppSpacing.s2),
            ListTile(
              leading: Icon(Icons.tune_rounded, color: colors.textSecondary),
              title: Text('播放音质', style: AppTypography.body.copyWith(color: colors.textPrimary)),
              subtitle: Text(
                '${settings.audioQuality.label} · ${settings.audioQuality.description}',
                style: AppTypography.caption.copyWith(color: colors.textSecondary),
              ),
              onTap: pickQuality,
            ),
            ListTile(
              leading: Icon(Icons.favorite_border_rounded, color: colors.textSecondary),
              title: Text('加入收藏', style: AppTypography.body.copyWith(color: colors.textPrimary)),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final added = await showAddToFavoriteDialog(context, track);
                if (added == true) playbackNotifier.setLiked(true);
                if (!context.mounted) return;
                Navigator.of(context).pop();
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      added == true ? '已加入收藏' : '未加入收藏',
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.download_outlined, color: colors.textSecondary),
              title: Text('下载到本机', style: AppTypography.body.copyWith(color: colors.textPrimary)),
              onTap: () {
                unawaited(downloadNotifier.enqueueTrack(track));
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已加入下载队列')),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.content_copy_rounded, color: colors.textSecondary),
              title: Text('复制 BV 号', style: AppTypography.body.copyWith(color: colors.textPrimary)),
              subtitle: Text(
                track.bvid ?? track.webUrl?.toString() ?? track.id,
                style: AppTypography.caption.copyWith(color: colors.textSecondary),
              ),
              onTap: () {
                final value = track.bvid ??
                    track.webUrl?.toString() ??
                    track.id;
                unawaited(Clipboard.setData(ClipboardData(text: value)));
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已复制：$value')),
                );
              },
            ),
            const SizedBox(height: AppSpacing.s2),
          ],
        ),
      ),
    );
  }
}

class _TrackTitleActions extends ConsumerWidget {
  const _TrackTitleActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final snapshot = ref.watch(
      playbackProvider.select(
        (state) => (track: state.track, liked: state.liked),
      ),
    );
    final track = snapshot.track;
    final notifier = ref.read(playbackProvider.notifier);
    final downloadQueue = ref.read(downloadQueueProvider.notifier);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track?.title ?? '-',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.titleL.copyWith(color: colors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.s1),
              Text(
                track?.artist ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
        IconButton(
          iconSize: 28,
          icon: Icon(
            snapshot.liked
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: snapshot.liked ? colors.brand : colors.textPrimary,
          ),
          onPressed: track == null
              ? null
              : () async {
                  final added = await showAddToFavoriteDialog(context, track);
                  if (added == true) notifier.setLiked(true);
                },
        ),
        IconButton(
          iconSize: 24,
          icon: Icon(Icons.download_outlined, color: colors.textSecondary),
          onPressed: track == null
              ? null
              : () => downloadQueue.enqueueTrack(track),
        ),
      ],
    );
  }
}

class _FullScreenProgressControls extends ConsumerWidget {
  const _FullScreenProgressControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final snapshot = ref.watch(
      playbackProvider.select(
        (state) => (
          position: state.position,
          duration: state.duration,
          progress: state.progress,
          bufferProgress: state.bufferProgress,
        ),
      ),
    );

    return Column(
      children: [
        BiliProgressBar(
          value: snapshot.progress,
          bufferValue: snapshot.bufferProgress,
          onChangeEnd: ref.read(playbackProvider.notifier).seekFraction,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              Format.duration(snapshot.position),
              style: AppTypography.caption.copyWith(color: colors.textTertiary),
            ),
            Text(
              Format.duration(snapshot.duration),
              style: AppTypography.caption.copyWith(color: colors.textTertiary),
            ),
          ],
        ),
      ],
    );
  }
}

IconData _playModeIcon(PlayMode mode) => switch (mode) {
  PlayMode.sequence => Icons.list_rounded,
  PlayMode.loopAll => Icons.repeat_rounded,
  PlayMode.loopOne => Icons.repeat_one_rounded,
  PlayMode.shuffle => Icons.shuffle_rounded,
};

class _FullScreenTransportControls extends ConsumerWidget {
  const _FullScreenTransportControls({required this.onQueue});

  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(
      playbackProvider.select(
        (state) => (
          isPlaying: state.isPlaying,
          mode: state.playMode,
        ),
      ),
    );
    final notifier = ref.read(playbackProvider.notifier);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _TransportIcon(
          icon: _playModeIcon(snapshot.mode),
          tooltip: snapshot.mode.label,
          active: snapshot.mode != PlayMode.sequence,
          onPressed: notifier.cyclePlayMode,
        ),
        _TransportIcon(
          icon: Icons.skip_previous_rounded,
          size: 40,
          onPressed: notifier.previous,
        ),
        PlayButton(
          isPlaying: snapshot.isPlaying,
          size: 64,
          onTap: notifier.togglePlay,
        ),
        _TransportIcon(
          icon: Icons.skip_next_rounded,
          size: 40,
          onPressed: notifier.next,
        ),
        _TransportIcon(
          icon: Icons.queue_music_rounded,
          tooltip: '队列 / 相关',
          onPressed: onQueue,
        ),
      ],
    );
  }
}

/// QQ 音乐主页同款多行歌词预览：以当前行为中心展示最多 5 行，
/// 当前行加粗放大高亮，邻近行按距离渐弱；无歌词时显示大字空态。
/// 点击可直接进入独立歌词页，与左滑手势互补，不占用额外按钮。
class _LyricsPreview extends ConsumerWidget {
  const _LyricsPreview({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final lyrics = ref.watch(nowPlayingLyricsProvider);
    final position = ref.watch(
      playbackProvider.select((state) => state.position),
    );
    final lines = lyrics.value ?? const <LyricLine>[];

    var currentIndex = -1;
    if (lines.isNotEmpty && lines.any((line) => line.time > Duration.zero)) {
      currentIndex = 0;
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].time > position) break;
        currentIndex = i;
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight;
        final preview = <Widget>[];
        if (currentIndex < 0) {
          preview.add(
            Text(
              '纯音乐，请欣赏',
              style: AppTypography.titleM.copyWith(
                color: colors.textSecondary,
              ),
            ),
          );
          if (maxHeight >= 64) {
            preview.add(const SizedBox(height: AppSpacing.s2));
            preview.add(
              Text(
                '左滑查看完整歌词',
                style: AppTypography.body.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            );
          }
        } else {
          // 优先展示当前行，再按由近到远顺序扩展，放不下即停止，
          // 避免多行歌词溢出到下方进度条。
          final candidates = <int>[currentIndex];
          for (var offset = 1; offset <= 2; offset++) {
            if (currentIndex + offset < lines.length) {
              candidates.add(currentIndex + offset);
            }
            if (currentIndex - offset >= 0) {
              candidates.add(currentIndex - offset);
            }
          }
          final shown = <int>[];
          var usedHeight = 0.0;
          for (final i in candidates) {
            final distance = (i - currentIndex).abs();
            final style = switch (distance) {
              0 => AppTypography.titleM.copyWith(
                  color: colors.brand,
                  fontWeight: FontWeight.w700,
                ),
              1 => AppTypography.titleS.copyWith(color: colors.textPrimary),
              _ => AppTypography.body.copyWith(color: colors.textSecondary),
            };
            final lineHeight =
                (style.fontSize ?? 14) * (style.height ?? 1.4) +
                    AppSpacing.s1 * 2;
            if (usedHeight + lineHeight > maxHeight && shown.isNotEmpty) break;
            shown.add(i);
            usedHeight += lineHeight;
          }
          shown.sort();
          for (final i in shown) {
            final distance = (i - currentIndex).abs();
            final style = switch (distance) {
              0 => AppTypography.titleM.copyWith(
                  color: colors.brand,
                  fontWeight: FontWeight.w700,
                ),
              1 => AppTypography.titleS.copyWith(color: colors.textPrimary),
              _ => AppTypography.body.copyWith(color: colors.textSecondary),
            };
            preview.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s1),
                child: Text(
                  lines[i].text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            );
          }
        }

        return ClipRect(
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.mdAll,
            child: Align(
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: preview,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LyricsPaneHost extends ConsumerWidget {
  const _LyricsPaneHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _LyricsPane(
      lyrics: ref.watch(nowPlayingLyricsProvider),
      position: ref.watch(playbackProvider.select((state) => state.position)),
      onSeek: ref.read(playbackProvider.notifier).seek,
    );
  }
}

class _QueuePaneHost extends ConsumerWidget {
  const _QueuePaneHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(
      playbackProvider.select(
        (state) => (queue: state.queue, currentTrackId: state.track?.id),
      ),
    );
    return _QueuePane(
      queue: snapshot.queue,
      currentTrackId: snapshot.currentTrackId,
      onPlay: (track) => ref
          .read(playbackProvider.notifier)
          .playTrack(track, queue: snapshot.queue),
    );
  }
}

class _HistoryPaneHost extends ConsumerWidget {
  const _HistoryPaneHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(
      libraryProvider.select((state) => state.recentHistory),
    );
    if (history.isEmpty) {
      return const _PanelMessage(
        title: '暂无已播放歌曲',
        subtitle: '播放过的歌曲会自动记录在这里，可随时回听。',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: AppSpacing.s2),
      itemCount: history.length,
      itemBuilder: (_, index) {
        final track = history[index];
        return _TrackTile(
          track: track,
          leadingText: '${index + 1}',
          onTap: () => ref
              .read(playbackProvider.notifier)
              .playTrack(track, queue: history),
        );
      },
    );
  }
}

class _RelatedPaneHost extends ConsumerWidget {
  const _RelatedPaneHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _RelatedPane(
      related: ref.watch(nowPlayingRelatedProvider),
      onPlay: (track, queue) =>
          ref.read(playbackProvider.notifier).playTrack(track, queue: queue),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onClose, this.onImmersive, this.onMore});

  final VoidCallback onClose;
  final VoidCallback? onImmersive;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.textPrimary,
              size: 30,
            ),
            onPressed: onClose,
          ),
          const Spacer(),
          const _PageIndicator(activePage: 0),
          const Spacer(),
          if (onImmersive != null)
            IconButton(
              tooltip: '沉浸模式',
              icon: Icon(Icons.fullscreen_rounded, color: colors.textPrimary),
              onPressed: onImmersive,
            ),
          IconButton(
            icon: Icon(Icons.more_horiz_rounded, color: colors.textPrimary),
            onPressed: onMore,
          ),
        ],
      ),
    );
  }
}

class _TransportIcon extends StatelessWidget {
  const _TransportIcon({
    required this.icon,
    required this.onPressed,
    this.active = false,
    this.size = 26,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool active;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return IconButton(
      iconSize: size,
      tooltip: tooltip,
      icon: Icon(icon, color: active ? colors.brand : colors.textSecondary),
      onPressed: onPressed,
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.activePage});

  final int activePage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: AppDuration.fast,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == activePage ? 14 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == activePage
                  ? colors.textPrimary
                  : colors.textSecondary.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _LyricsProgressControls extends ConsumerWidget {
  const _LyricsProgressControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final snapshot = ref.watch(
      playbackProvider.select(
        (state) => (
          position: state.position,
          duration: state.duration,
          progress: state.progress,
          bufferProgress: state.bufferProgress,
          isPlaying: state.isPlaying,
        ),
      ),
    );
    final notifier = ref.read(playbackProvider.notifier);

    return Column(
      children: [
        BiliProgressBar(
          value: snapshot.progress,
          bufferValue: snapshot.bufferProgress,
          onChangeEnd: notifier.seekFraction,
        ),
        const SizedBox(height: AppSpacing.s2),
        Row(
          children: [
            Expanded(
              child: Text(
                '${Format.duration(snapshot.position)} / ${Format.duration(snapshot.duration)}',
                style: AppTypography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            PlayButton(
              isPlaying: snapshot.isPlaying,
              size: 52,
              onTap: notifier.togglePlay,
            ),
          ],
        ),
      ],
    );
  }
}

/// 非全屏弹出页：正在播放（队列）/ 已播放歌曲（最近播放）/ 相关 三段共用同一弹层。
class _QueueSheet extends ConsumerStatefulWidget {
  const _QueueSheet();

  @override
  ConsumerState<_QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends ConsumerState<_QueueSheet> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.of(context);
    final queueCount = ref.watch(
      playbackProvider.select((state) => state.queue.length),
    );
    final historyCount = ref.watch(
      libraryProvider.select((state) => state.recentHistory.length),
    );
    final sheetHeight = (media.size.height * 0.72).clamp(360.0, 720.0);

    return Container(
      height: sheetHeight,
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: AppSpacing.s3),
              decoration: BoxDecoration(
                color: colors.bgHighlight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            _SheetTabs(
              index: _tab,
              queueCount: queueCount,
              historyCount: historyCount,
              onChanged: (index) => setState(() => _tab = index),
            ),
            const Divider(height: 1),
            if (_tab == 0) const _QueueToolbar(),
            Expanded(
              child: switch (_tab) {
                0 => const _QueuePaneHost(),
                1 => const _HistoryPaneHost(),
                _ => const _RelatedPaneHost(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTabs extends StatelessWidget {
  const _SheetTabs({
    required this.index,
    required this.queueCount,
    required this.historyCount,
    required this.onChanged,
  });

  final int index;
  final int queueCount;
  final int historyCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labels = <String>[
      '正在播放 $queueCount',
      '已播歌曲 $historyCount',
      '相关',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s4),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(i),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: AppSpacing.s1),
                    Text(
                      labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        color: i == index
                            ? colors.textPrimary
                            : colors.textSecondary,
                        fontWeight: i == index
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s2),
                    Container(
                      width: 24,
                      height: 2,
                      decoration: BoxDecoration(
                        color: i == index ? colors.brand : Colors.transparent,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QueueToolbar extends ConsumerWidget {
  const _QueueToolbar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final mode = ref.watch(
      playbackProvider.select((state) => state.playMode),
    );
    final notifier = ref.read(playbackProvider.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s4,
        vertical: AppSpacing.s2,
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: AppRadius.smAll,
            onTap: notifier.cyclePlayMode,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _playModeIcon(mode),
                  size: 20,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.s1),
                Text(
                  mode.label,
                  style: AppTypography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LyricsPane extends StatefulWidget {
  const _LyricsPane({
    required this.lyrics,
    required this.position,
    this.onSeek,
  });

  final AsyncValue<List<LyricLine>> lyrics;
  final Duration position;
  final ValueChanged<Duration>? onSeek;

  @override
  State<_LyricsPane> createState() => _LyricsPaneState();
}

class _LyricsPaneState extends State<_LyricsPane> {
  final _controller = ScrollController();
  final _lineKeys = <GlobalKey>[];
  int? _lastCenteredIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return widget.lyrics.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const _PanelMessage(title: '未找到歌词', subtitle: '当前曲目暂时没有匹配到可用歌词。'),
      data: (lines) {
        if (lines.isEmpty) {
          return const _PanelMessage(
            title: '未找到歌词',
            subtitle: '会优先使用 B 站字幕，再尝试匹配 LRCLIB 歌词。',
          );
        }
        _syncLineKeys(lines.length);
        final currentIndex = _currentLyricIndex(lines, widget.position);
        _scheduleCenterCurrentLine(currentIndex);
        final timed = currentIndex >= 0;

        return ListView.builder(
          controller: _controller,
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.s1,
            vertical: timed ? AppSpacing.s8 : AppSpacing.s3,
          ),
          itemCount: lines.length,
          itemBuilder: (_, i) {
            final current = i == currentIndex;
            final line = lines[i];
            return InkWell(
              onTap: timed && widget.onSeek != null
                  ? () => widget.onSeek!(line.time)
                  : null,
              child: Padding(
                key: _lineKeys[i],
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.s2),
                child: AnimatedDefaultTextStyle(
                  duration: AppDuration.fast,
                  curve: Curves.easeOut,
                  style: (current ? AppTypography.titleS : AppTypography.body)
                      .copyWith(
                        color: current ? colors.brand : colors.textSecondary,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                      ),
                  child: Text(
                    line.text,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _syncLineKeys(int length) {
    if (_lineKeys.length == length) return;
    if (_lineKeys.length > length) {
      _lineKeys.removeRange(length, _lineKeys.length);
      return;
    }
    _lineKeys.addAll(
      List<GlobalKey>.generate(length - _lineKeys.length, (_) => GlobalKey()),
    );
  }

  void _scheduleCenterCurrentLine(int index) {
    if (index < 0 || _lastCenteredIndex == index) return;
    _lastCenteredIndex = index;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index >= _lineKeys.length) return;
      final context = _lineKeys[index].currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.45,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  int _currentLyricIndex(List<LyricLine> lines, Duration position) {
    final timed = lines.any((line) => line.time > Duration.zero);
    if (!timed) return -1;
    var index = 0;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time > position) break;
      index = i;
    }
    return index;
  }
}

class _QueuePane extends StatelessWidget {
  const _QueuePane({
    required this.queue,
    required this.currentTrackId,
    required this.onPlay,
  });

  final List<Track> queue;
  final String? currentTrackId;
  final ValueChanged<Track> onPlay;

  @override
  Widget build(BuildContext context) {
    if (queue.isEmpty) {
      return const _PanelMessage(title: '队列为空', subtitle: '播放搜索结果或歌单后会形成播放队列。');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: AppSpacing.s2),
      itemCount: queue.length,
      itemBuilder: (_, index) {
        final track = queue[index];
        final selected = track.id == currentTrackId;
        return _TrackTile(
          track: track,
          selected: selected,
          leadingText: '${index + 1}',
          trailing: selected
              ? Icon(
                  Icons.graphic_eq_rounded,
                  size: 18,
                  color: context.colors.brand,
                )
              : null,
          onTap: () => onPlay(track),
        );
      },
    );
  }
}

class _RelatedPane extends StatelessWidget {
  const _RelatedPane({required this.related, required this.onPlay});

  final AsyncValue<List<Track>> related;
  final void Function(Track track, List<Track> queue) onPlay;

  @override
  Widget build(BuildContext context) {
    return related.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const _PanelMessage(title: '暂无相关音乐', subtitle: '当前曲目没有匹配到相似音乐内容。'),
      data: (tracks) {
        if (tracks.isEmpty) {
          return const _PanelMessage(
            title: '暂无相关音乐',
            subtitle: '换一首带有明确标题和 UP 信息的音乐再试。',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(top: AppSpacing.s2),
          itemCount: tracks.length,
          itemBuilder: (_, index) {
            final track = tracks[index];
            return _TrackTile(track: track, onTap: () => onPlay(track, tracks));
          },
        );
      },
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    this.selected = false,
    this.leadingText,
    this.trailing,
    this.onTap,
  });

  final Track track;
  final bool selected;
  final String? leadingText;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected ? colors.bgHighlight : Colors.transparent,
      borderRadius: AppRadius.smAll,
      child: InkWell(
        borderRadius: AppRadius.smAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s2,
            vertical: AppSpacing.s2,
          ),
          child: Row(
            children: [
              if (leadingText != null) ...[
                SizedBox(
                  width: 24,
                  child: Text(
                    leadingText!,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption.copyWith(
                      color: selected ? colors.brand : colors.textTertiary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s2),
              ],
              SizedBox(
                width: 44,
                height: 44,
                child: CoverImage(
                  url: track.coverUrl,
                  gradientSeed: track.gradientSeed,
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        color: selected ? colors.brand : colors.textPrimary,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.s2),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PanelMessage extends StatelessWidget {
  const _PanelMessage({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.titleS.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(height: AppSpacing.s2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
