import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/cover_image.dart';
import '../../shared/widgets/favorite_folder_dialogs.dart';
import '../../state/providers.dart';
import 'playlist_views.dart';

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  final _trackSearchController = TextEditingController();
  Timer? _trackSearchDebounce;

  @override
  void dispose() {
    _trackSearchDebounce?.cancel();
    _trackSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppLayout.desktopBreakpoint;
    final pad = isDesktop ? AppSpacing.s6 : AppSpacing.s4;

    final auth = ref.watch(authProvider);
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

    final recentTracks = library.recentHistory;
    final playlists = <PlaylistViewData>[
      PlaylistViewData.recent(recentTracks.length),
      PlaylistViewData.downloads(downloadedTracks.length, libraryDownloadsPlaylistId),
      ...library.folders.map(PlaylistViewData.folder),
    ];
    final selected = _selectedPlaylist(playlists, library.selectedFolderId);
    final selectedTracks = switch (selected.kind) {
      PlaylistKind.recent => _filterTracks(recentTracks, library.trackKeyword),
      PlaylistKind.downloads => _filterTracks(
        downloadedTracks,
        library.trackKeyword,
      ),
      PlaylistKind.folder => library.selectedFolderTracks,
    };

    final playlistDetail = PlaylistDetailView(
      playlist: selected,
      tracks: selectedTracks,
      trackKeyword: library.trackKeyword,
      isLoadingTracks:
          library.isLoading && selected.kind == PlaylistKind.folder,
      searchController: _trackSearchController,
      currentTrackId: playback.trackId,
      isCurrentTrackPlaying: playback.isPlaying,
      downloadedKeys: downloadedKeys,
      onSearchChanged: _scheduleTrackSearch,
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
          ? (tracks, target) => libraryNotifier.moveTracksToFavoriteFolder(
              tracks,
              selected.mediaId!,
              target.mediaId,
            )
          : null,
      onCopyTracks: selected.kind == PlaylistKind.folder
          ? (tracks, target) => libraryNotifier.copyTracksToFavoriteFolder(
              tracks,
              selected.mediaId!,
              target.mediaId,
            )
          : null,
    );

    // 移动端：本页只展示歌单列表，点某歌单 push 独立详情页。
    // 桌面端：sidebar 负责选歌单，本页主区直接显示详情，保持原样。
    final content = isDesktop
        ? playlistDetail
        : _PlaylistList(
            playlists: playlists,
            selectedId: selected.id,
            isLoading: library.isLoading,
            canCreate: auth.isSignedIn,
            onCreate: auth.isSignedIn
                ? () => showCreateFavoriteFolderDialog(context)
                : () => context.go('/settings'),
            onSelect: _openPlaylistDetail,
            onHideFolder: (playlist) => _hidePlaylist(context, playlist),
            onRestoreHidden: () => context.push('/hidden-folders'),
          );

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
                  Text(
                    '我的歌单',
                    style: AppTypography.titleL.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  if (!auth.isSignedIn) ...[
                    const SizedBox(height: AppSpacing.s3),
                    Text(
                      '登录后可同步 B 站收藏夹；最近播放和我的下载可直接使用。',
                      style: AppTypography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s5),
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
            sliver: isDesktop
                ? playlistDetail
                : SliverToBoxAdapter(child: content),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s12)),
        ],
      ),
    );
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

  PlaylistViewData _selectedPlaylist(
    List<PlaylistViewData> playlists,
    int? selectedFolderId,
  ) {
    if (selectedFolderId == null) return playlists.first;
    for (final playlist in playlists) {
      if (playlist.mediaId == selectedFolderId) return playlist;
    }
    return playlists.first;
  }

  void _selectPlaylist(PlaylistViewData playlist) {
    _trackSearchDebounce?.cancel();
    _trackSearchController.clear();
    final notifier = ref.read(libraryProvider.notifier);
    switch (playlist.kind) {
      case PlaylistKind.recent:
        notifier.selectRecent();
      case PlaylistKind.downloads:
        notifier.selectDownloads();
      case PlaylistKind.folder:
        notifier.selectFolder(playlist.mediaId!);
    }
  }

  /// 移动端点击歌单：先在 provider 里选中并加载歌曲，再 push 独立详情页。
  void _openPlaylistDetail(PlaylistViewData playlist) {
    _selectPlaylist(playlist);
    context.push('/library/playlist/${playlist.id}');
  }

  Future<void> _hidePlaylist(
    BuildContext context,
    PlaylistViewData playlist,
  ) async {
    final mediaId = playlist.mediaId;
    if (playlist.kind != PlaylistKind.folder || mediaId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.bgElevated,
          title: Text(
            '隐藏歌单',
            style: AppTypography.titleM.copyWith(color: colors.textPrimary),
          ),
          content: Text(
            '只会在 BiliTune 中隐藏「${playlist.title}」，不会删除 B 站账号里的收藏夹。',
            style: AppTypography.body.copyWith(color: colors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('隐藏'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    _trackSearchDebounce?.cancel();
    _trackSearchController.clear();
    await ref.read(libraryProvider.notifier).hideFavoriteFolder(mediaId);
    if (!context.mounted) return;
    final colors = context.colors;
    showAppToast(
      context,
      message: '已在 BiliTune 中隐藏「${playlist.title}」',
      icon: Icons.visibility_off_rounded,
      accentColor: colors.info,
      actionLabel: '撤销',
      onAction: () => unawaited(
        ref.read(libraryProvider.notifier).unhideFavoriteFolder(mediaId),
      ),
    );
  }

  void _scheduleTrackSearch(String value) {
    _trackSearchDebounce?.cancel();
    _trackSearchDebounce = Timer(const Duration(milliseconds: 350), () {
      ref.read(libraryProvider.notifier).searchSelectedTracks(value);
    });
  }
}

class _PlaylistList extends StatelessWidget {
  const _PlaylistList({
    required this.playlists,
    required this.selectedId,
    required this.isLoading,
    required this.canCreate,
    required this.onCreate,
    required this.onSelect,
    required this.onHideFolder,
    required this.onRestoreHidden,
  });

  final List<PlaylistViewData> playlists;
  final String selectedId;
  final bool isLoading;
  final bool canCreate;
  final VoidCallback onCreate;
  final void Function(PlaylistViewData playlist) onSelect;
  final void Function(PlaylistViewData playlist) onHideFolder;
  final VoidCallback onRestoreHidden;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.s4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '歌单',
                    style: AppTypography.titleS.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '恢复隐藏的歌单',
                  onPressed: onRestoreHidden,
                  icon: Icon(
                    Icons.restore_from_trash_outlined,
                    color: colors.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: canCreate ? '新建歌单' : '登录同步收藏夹',
                  onPressed: onCreate,
                  icon: Icon(
                    canCreate ? Icons.add_rounded : Icons.login_rounded,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (isLoading) const LinearProgressIndicator(minHeight: 2),
          for (final playlist in playlists)
            _PlaylistListTile(
              playlist: playlist,
              selected: playlist.id == selectedId,
              onTap: () => onSelect(playlist),
              onHide: playlist.kind == PlaylistKind.folder
                  ? () => onHideFolder(playlist)
                  : null,
            ),
        ],
      ),
    );
  }
}


class _PlaylistListTile extends StatefulWidget {
  const _PlaylistListTile({
    required this.playlist,
    required this.selected,
    required this.onTap,
    required this.onHide,
  });

  final PlaylistViewData playlist;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onHide;

  @override
  State<_PlaylistListTile> createState() => _PlaylistListTileState();
}

class _PlaylistListTileState extends State<_PlaylistListTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s4,
            vertical: AppSpacing.s3,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.bgActive
                : (_hover ? colors.bgHighlight : Colors.transparent),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: CoverImage(
                  url: widget.playlist.coverUrl,
                  gradientSeed: widget.playlist.gradientSeed,
                ),
              ),
              const SizedBox(width: AppSpacing.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.playlist.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // 隐藏按钮常显：移动端点击歌单会立刻进详情页，列表页不会进入
              // selected 态，靠 hover/selected 才显示会让隐藏入口几乎无法触达。
              if (widget.onHide != null)
                GestureDetector(
                  // 吞掉点击，避免触发父级 tile 的 onTap（进详情页）。
                  onTap: () {},
                  child: Tooltip(
                    message: '在 BiliTune 中隐藏',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: Icon(
                        Icons.visibility_off_outlined,
                        color: colors.textTertiary,
                      ),
                      onPressed: widget.onHide,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

