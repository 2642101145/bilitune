import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../shared/widgets/cover_image.dart';
import '../../shared/widgets/track_row.dart';
import '../../state/providers.dart';

/// 歌单列表项与详情视图的共享模型/组件。
/// 列表页（LibraryPage / desktop sidebar）与移动端独立详情页共用，
/// 避免两处复制同一套歌单展示逻辑。

enum PlaylistKind { recent, downloads, folder }

class PlaylistViewData {
  const PlaylistViewData({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.gradientSeed,
    required this.kind,
    this.mediaId,
    this.coverUrl,
    this.intro,
  });

  factory PlaylistViewData.recent(int count) {
    return PlaylistViewData(
      id: 'recent',
      title: '最近播放',
      subtitle: '$count 首',
      gradientSeed: 12,
      kind: PlaylistKind.recent,
    );
  }

  factory PlaylistViewData.downloads(int count, int downloadsPlaylistId) {
    return PlaylistViewData(
      id: 'downloads',
      mediaId: downloadsPlaylistId,
      title: '我的下载',
      subtitle: '$count 首',
      gradientSeed: 18,
      kind: PlaylistKind.downloads,
    );
  }

  factory PlaylistViewData.folder(BiliFavoriteFolder folder) {
    return PlaylistViewData(
      id: 'folder-${folder.mediaId}',
      mediaId: folder.mediaId,
      title: folder.title,
      subtitle: '${folder.mediaCount} 首',
      gradientSeed: folder.gradientSeed,
      coverUrl: folder.coverUrl,
      intro: folder.intro,
      kind: PlaylistKind.folder,
    );
  }

  final String id;
  final int? mediaId;
  final String title;
  final String subtitle;
  final int gradientSeed;
  final PlaylistKind kind;
  final String? coverUrl;
  final String? intro;

  String get badge => switch (kind) {
    PlaylistKind.recent => '自动歌单',
    PlaylistKind.downloads => '本地歌单',
    PlaylistKind.folder => 'B 站收藏夹',
  };

  String get emptyText => switch (kind) {
    PlaylistKind.recent => '还没有最近播放记录',
    PlaylistKind.downloads => '还没有已下载歌曲',
    PlaylistKind.folder => '这个歌单还没有内容',
  };
}

class TrackSearchField extends StatelessWidget {
  const TrackSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s3),
      decoration: BoxDecoration(
        color: colors.bgHighlight,
        borderRadius: AppRadius.pillAll,
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 20, color: colors.textTertiary),
          const SizedBox(width: AppSpacing.s2),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: AppTypography.body.copyWith(color: colors.textPrimary),
              decoration: InputDecoration(
                hintText: '搜索当前歌单的歌曲',
                hintStyle: AppTypography.body.copyWith(
                  color: colors.textTertiary,
                ),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PlaylistDetailView extends StatelessWidget {
  const PlaylistDetailView({
    super.key,
    required this.playlist,
    required this.tracks,
    required this.trackKeyword,
    required this.isLoadingTracks,
    required this.searchController,
    required this.currentTrackId,
    required this.isCurrentTrackPlaying,
    required this.downloadedKeys,
    required this.onSearchChanged,
    required this.onPlayTrack,
    required this.onPlayAll,
    required this.onRemoveTrack,
  });

  final PlaylistViewData playlist;
  final List<Track> tracks;
  final String trackKeyword;
  final bool isLoadingTracks;
  final TextEditingController searchController;
  final String? currentTrackId;
  final bool isCurrentTrackPlaying;
  final Set<String> downloadedKeys;
  final ValueChanged<String> onSearchChanged;
  final void Function(Track track) onPlayTrack;
  final VoidCallback? onPlayAll;
  final void Function(Track track)? onRemoveTrack;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // 返回 Sliver 组：歌曲行交给 SliverList.builder 按视口懒构建，
    // 避免大歌单一次把所有 TrackRow + 封面 widget 全建出来。
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.s5),
                decoration: BoxDecoration(
                  borderRadius: AppRadius.mdAll,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.brand.withValues(alpha: 0.7),
                      colors.accent.withValues(alpha: 0.35),
                      colors.bgElevated,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 132,
                      height: 132,
                      child: CoverImage(
                        url: playlist.coverUrl,
                        gradientSeed: playlist.gradientSeed,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playlist.badge,
                            style: AppTypography.overline.copyWith(
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s2),
                          Text(
                            playlist.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleL.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s2),
                          Text(
                            playlist.intro?.isNotEmpty ?? false
                                ? playlist.intro!
                                : playlist.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body.copyWith(
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.s4),
                          FilledButton.icon(
                            onPressed: onPlayAll,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('播放'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s5),
              Row(
                children: [
                  Expanded(
                    child: TrackSearchField(
                      controller: searchController,
                      onChanged: onSearchChanged,
                    ),
                  ),
                  if (trackKeyword.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.s2),
                    IconButton(
                      tooltip: '清空搜索',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              if (isLoadingTracks) ...[
                const SizedBox(height: AppSpacing.s3),
                const LinearProgressIndicator(minHeight: 2),
              ],
              const SizedBox(height: AppSpacing.s4),
              if (tracks.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.s5),
                  decoration: BoxDecoration(
                    color: colors.bgElevated,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Text(
                    trackKeyword.isNotEmpty ? '没有找到匹配的歌曲' : playlist.emptyText,
                    style: AppTypography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (tracks.isNotEmpty)
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, i) {
              final track = tracks[i];
              final downloadKey = downloadTrackKey(track);
              return TrackRow(
                index: i,
                track: track,
                isCurrent: currentTrackId == track.id,
                isPlaying: isCurrentTrackPlaying && currentTrackId == track.id,
                liked: playlist.kind == PlaylistKind.folder,
                downloaded: downloadKey != null &&
                    downloadedKeys.contains(downloadKey),
                onLike: onRemoveTrack == null
                    ? null
                    : () => onRemoveTrack!(track),
                onTap: () => onPlayTrack(track),
              );
            },
          ),
      ],
    );
  }
}
