import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../state/providers.dart';
import 'playlist_views.dart';

/// 移动端歌单详情页：由歌单列表 push 进来，独立全屏页，自带返回 AppBar。
/// 歌单数据走全局 libraryProvider（列表页点击时已选中并加载），本页只负责展示
/// 与播放/搜索/取消收藏交互，不重复维护歌单状态。
class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});

  /// 形如 `recent` / `downloads` / `folder-{mediaId}`。
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() =>
      _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    // 列表页点击时已调用 select* 选中歌单；这里做一次兜底，保证深链/重建
    // 直接进入详情页时也能加载正确内容。
    unawaited(_ensureSelected());
  }

  Future<void> _ensureSelected() async {
    final notifier = ref.read(libraryProvider.notifier);
    final id = widget.playlistId;
    final library = ref.read(libraryProvider);
    if (id == 'recent') {
      notifier.selectRecent();
      return;
    }
    if (id == 'downloads') {
      notifier.selectDownloads();
      return;
    }
    final mediaId = int.tryParse(id.replaceFirst('folder-', ''));
    if (mediaId == null) return;
    // 已选中同一个歌单且有数据时不重复请求，避免详情页打开瞬间二次加载。
    if (library.selectedFolderId == mediaId &&
        library.selectedFolderTracks.isNotEmpty) {
      return;
    }
    await notifier.selectFolder(mediaId);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _scheduleSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(libraryProvider.notifier).searchSelectedTracks(value);
    });
  }

  List<Track> _filterTracks(List<Track> tracks, String query) {
    if (query.isEmpty) return tracks;
    final lower = query.toLowerCase();
    return tracks
        .where(
          (track) =>
              track.title.toLowerCase().contains(lower) ||
              track.artist.toLowerCase().contains(lower),
        )
        .toList(growable: false);
  }

  PlaylistViewData _resolvePlaylist(
    LibraryState library,
    List<Track> downloadedTracks,
  ) {
    final playlists = <PlaylistViewData>[
      PlaylistViewData.recent(library.recentHistory.length),
      PlaylistViewData.downloads(
        downloadedTracks.length,
        libraryDownloadsPlaylistId,
      ),
      ...library.folders.map(PlaylistViewData.folder),
    ];
    for (final playlist in playlists) {
      if (playlist.id == widget.playlistId) return playlist;
    }
    return playlists.first;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final pad = width >= AppLayout.desktopBreakpoint
        ? AppSpacing.s6
        : AppSpacing.s4;

    final library = ref.watch(libraryProvider);
    final downloadedKeys = ref.watch(downloadedTrackKeysProvider);
    final downloadedTracks = ref.read(downloadQueueProvider).downloadedTracks;
    final playback = ref.watch(
      playbackProvider.select(
        (state) => (trackId: state.track?.id, isPlaying: state.isPlaying),
      ),
    );
    final playbackNotifier = ref.read(playbackProvider.notifier);
    final libraryNotifier = ref.read(libraryProvider.notifier);

    final selected = _resolvePlaylist(library, downloadedTracks);
    final selectedTracks = switch (selected.kind) {
      PlaylistKind.recent => _filterTracks(
        library.recentHistory,
        library.trackKeyword,
      ),
      PlaylistKind.downloads => _filterTracks(
        downloadedTracks,
        library.trackKeyword,
      ),
      PlaylistKind.folder => library.selectedFolderTracks,
    };

    // 本页是 library branch 的子路由，外层 MobileShell 已提供 MiniPlayer +
    // 底部 tabs + SafeArea，这里只渲染页面内容，不能再套 Scaffold/AppBar。
    return RefreshIndicator(
      onRefresh: libraryNotifier.refresh,
      color: colors.brand,
      backgroundColor: colors.bgElevated,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, AppSpacing.s4, pad, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: '返回',
                        icon: const Icon(Icons.arrow_back_rounded),
                        onPressed: () => context.pop(),
                        color: colors.textPrimary,
                      ),
                      const SizedBox(width: AppSpacing.s2),
                      Expanded(
                        child: Text(
                          selected.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleM.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  if (library.errorMessage != null) ...[
                    Text(
                      library.errorMessage!,
                      style: AppTypography.caption.copyWith(
                        color: colors.error,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s4),
                  ],
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: PlaylistDetailView(
              playlist: selected,
              tracks: selectedTracks,
              trackKeyword: library.trackKeyword,
              isLoadingTracks:
                  library.isLoading && selected.kind == PlaylistKind.folder,
              searchController: _searchController,
              currentTrackId: playback.trackId,
              isCurrentTrackPlaying: playback.isPlaying,
              downloadedKeys: downloadedKeys,
              onSearchChanged: _scheduleSearch,
              onPlayTrack: (track) => playbackNotifier.playTrack(
                track,
                queue: selectedTracks,
                fromPlaylist: selected.kind == PlaylistKind.folder,
              ),
              onPlayAll: selectedTracks.isEmpty
                  ? null
                  : () => playbackNotifier.playTrack(
                      selectedTracks.first,
                      queue: selectedTracks,
                      fromPlaylist: selected.kind == PlaylistKind.folder,
                    ),
              onRemoveTrack: selected.kind == PlaylistKind.folder
                  ? (track) => libraryNotifier.removeTrackFromFavoriteFolder(
                      track,
                      selected.mediaId!,
                    )
                  : null,
              targetFolders: library.folders,
              onRemoveTracks: selected.kind == PlaylistKind.folder
                  ? (tracks) => libraryNotifier.removeTracksFromFavoriteFolder(
                      tracks,
                      selected.mediaId!,
                    )
                  : null,
              onMoveTracks: selected.kind == PlaylistKind.folder
                  ? (tracks, target) =>
                      libraryNotifier.moveTracksToFavoriteFolder(
                        tracks,
                        selected.mediaId!,
                        target.mediaId,
                      )
                  : null,
              onCopyTracks: selected.kind == PlaylistKind.folder
                  ? (tracks, target) =>
                      libraryNotifier.copyTracksToFavoriteFolder(
                        tracks,
                        selected.mediaId!,
                        target.mediaId,
                      )
                  : null,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s12)),
        ],
      ),
    );
  }
}

