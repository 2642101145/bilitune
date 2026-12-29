import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../shared/widgets/app_toast.dart';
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

class PlaylistDetailView extends StatefulWidget {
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
    this.targetFolders = const <BiliFavoriteFolder>[],
    this.onRemoveTracks,
    this.onMoveTracks,
    this.onCopyTracks,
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

  /// 批量移动/复制的可选目标歌单，由调用方传入 library.folders。
  final List<BiliFavoriteFolder> targetFolders;
  final Future<int> Function(List<Track> tracks)? onRemoveTracks;
  final Future<int> Function(
    List<Track> tracks,
    BiliFavoriteFolder target,
  )? onMoveTracks;
  final Future<int> Function(
    List<Track> tracks,
    BiliFavoriteFolder target,
  )? onCopyTracks;

  @override
  State<PlaylistDetailView> createState() => _PlaylistDetailViewState();
}

class _PlaylistDetailViewState extends State<PlaylistDetailView> {
  bool _manageMode = false;
  bool _busy = false;
  final Set<String> _selected = <String>{};

  bool get _canManage =>
      widget.playlist.kind == PlaylistKind.folder &&
      widget.onRemoveTracks != null &&
      widget.onMoveTracks != null &&
      widget.onCopyTracks != null;

  List<Track> get _selectedTracks => widget.tracks
      .where((track) => _selected.contains(track.id))
      .toList(growable: false);

  List<BiliFavoriteFolder> get _targetFolders => widget.targetFolders
      .where((folder) => folder.mediaId != widget.playlist.mediaId)
      .toList(growable: false);

  void _toggleSelection(String trackId) {
    setState(() {
      if (!_selected.remove(trackId)) _selected.add(trackId);
    });
  }

  void _toggleSelectAll() {
    setState(() {
      final allSelected = _selectedTracks.length == widget.tracks.length &&
          widget.tracks.isNotEmpty;
      if (allSelected) {
        _selected.clear();
      } else {
        _selected.addAll(widget.tracks.map((track) => track.id));
      }
    });
  }

  Future<void> _runBatch({
    required Future<int> Function(List<Track> selected) action,
    required String successLabel,
  }) async {
    final selected = _selectedTracks;
    if (selected.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final count = await action(selected);
      if (!mounted) return;
      showAppToast(
        context,
        message: '$successLabel $count 首',
        icon: Icons.check_circle_outline_rounded,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        message: '操作失败：$error',
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRemove() async {
    final count = _selectedTracks.length;
    if (count == 0 || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('移除收藏'),
        content: Text(
          '确定从「${widget.playlist.title}」移除选中的 $count 首歌曲？\n'
          '移除后这些歌曲的长期缓存会转为临时缓存。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBatch(
      action: (selected) => widget.onRemoveTracks!(selected),
      successLabel: '已移除',
    );
  }

  Future<void> _pickTargetFolder({required bool move}) async {
    final candidates = _targetFolders;
    if (candidates.isEmpty || _busy) return;
    final target = await showDialog<BiliFavoriteFolder>(
      context: context,
      builder: (dialogContext) {
        final dialogColors = dialogContext.colors;
        return AlertDialog(
          title: Text(move ? '移动到歌单' : '复制到歌单'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: candidates.length,
              itemBuilder: (listContext, index) {
                final folder = candidates[index];
                return ListTile(
                  title: Text(
                    folder.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body.copyWith(
                      color: dialogColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${folder.mediaCount} 首',
                    style: AppTypography.caption.copyWith(
                      color: dialogColors.textSecondary,
                    ),
                  ),
                  onTap: () =>
                      Navigator.of(dialogContext).pop<BiliFavoriteFolder>(folder),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
          ],
        );
      },
    );
    if (target == null || !mounted) return;
    await _runBatch(
      action: (selected) => move
          ? widget.onMoveTracks!(selected, target)
          : widget.onCopyTracks!(selected, target),
      successLabel: move
          ? '已移动到「${target.title}」'
          : '已复制到「${target.title}」',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final playlist = widget.playlist;
    final tracks = widget.tracks;
    final selectedCount = _selectedTracks.length;
    final allSelected =
        tracks.isNotEmpty && selectedCount == tracks.length;
    final targets = _targetFolders;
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
                            onPressed: _manageMode ? null : widget.onPlayAll,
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
                  if (!_manageMode)
                    Expanded(
                      child: TrackSearchField(
                        controller: widget.searchController,
                        onChanged: widget.onSearchChanged,
                      ),
                    ),
                  if (!_manageMode && widget.trackKeyword.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.s2),
                    IconButton(
                      tooltip: '清空搜索',
                      onPressed: () {
                        widget.searchController.clear();
                        widget.onSearchChanged('');
                      },
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  if (!_manageMode && _canManage) ...[
                    const SizedBox(width: AppSpacing.s2),
                    IconButton(
                      tooltip: '批量管理',
                      onPressed: tracks.isEmpty
                          ? null
                          : () => setState(() {
                              _manageMode = true;
                              _selected.clear();
                            }),
                      icon: Icon(
                        Icons.checklist_rounded,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                  if (_manageMode) ...[
                    Text(
                      '已选 $selectedCount 首',
                      style: AppTypography.body.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _busy ? null : _toggleSelectAll,
                      child: Text(allSelected ? '取消全选' : '全选'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _manageMode = false;
                              _selected.clear();
                            }),
                      child: const Text('完成'),
                    ),
                  ],
                ],
              ),
              if (_manageMode) ...[
                const SizedBox(height: AppSpacing.s3),
                Wrap(
                  spacing: AppSpacing.s2,
                  runSpacing: AppSpacing.s2,
                  children: [
                    _ManageAction(
                      label: '移除收藏',
                      icon: Icons.delete_outline_rounded,
                      enabled: selectedCount > 0 && !_busy,
                      onPressed: _confirmRemove,
                    ),
                    _ManageAction(
                      label: '移动到...',
                      icon: Icons.drive_file_move_outlined,
                      enabled: selectedCount > 0 && targets.isNotEmpty && !_busy,
                      onPressed: () => _pickTargetFolder(move: true),
                    ),
                    _ManageAction(
                      label: '复制到...',
                      icon: Icons.content_copy_rounded,
                      enabled: selectedCount > 0 && targets.isNotEmpty && !_busy,
                      onPressed: () => _pickTargetFolder(move: false),
                    ),
                  ],
                ),
                if (_busy) ...[
                  const SizedBox(height: AppSpacing.s2),
                  const LinearProgressIndicator(minHeight: 2),
                ],
              ],
              if (widget.isLoadingTracks) ...[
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
                    widget.trackKeyword.isNotEmpty
                        ? '没有找到匹配的歌曲'
                        : playlist.emptyText,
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
                isCurrent: widget.currentTrackId == track.id,
                isPlaying: widget.isCurrentTrackPlaying &&
                    widget.currentTrackId == track.id,
                liked: playlist.kind == PlaylistKind.folder,
                downloaded: downloadKey != null &&
                    widget.downloadedKeys.contains(downloadKey),
                selectionMode: _manageMode,
                selected: _selected.contains(track.id),
                onSelectionChanged: () => _toggleSelection(track.id),
                onLike: widget.onRemoveTrack == null
                    ? null
                    : () => widget.onRemoveTrack!(track),
                onTap: () => widget.onPlayTrack(track),
              );
            },
          ),
      ],
    );
  }
}

class _ManageAction extends StatelessWidget {
  const _ManageAction({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return OutlinedButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.textPrimary,
        side: BorderSide(color: colors.textPrimary.withValues(alpha: 0.16)),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s3,
          vertical: AppSpacing.s2,
        ),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
