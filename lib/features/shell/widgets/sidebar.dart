import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/mock/mock_data.dart';
import '../../../data/models/models.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../../shared/widgets/favorite_folder_dialogs.dart';
import '../../../state/providers.dart';

class Sidebar extends ConsumerWidget {
  const Sidebar({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final width = collapsed
        ? AppLayout.sidebarCollapsedWidth
        : AppLayout.sidebarWidth;
    final library = ref.watch(libraryProvider);
    final downloads = ref.watch(downloadQueueProvider);
    final auth = ref.watch(authProvider);
    final libraryNotifier = ref.read(libraryProvider.notifier);
    final onCreatePlaylist = auth.isSignedIn
        ? () => showCreateFavoriteFolderDialog(context)
        : () => context.go('/settings');
    final folders = library.folders.isEmpty
        ? MockData.libraryFolders
        : library.folders
              .map((folder) => folder.toCardItem())
              .toList(growable: false);

    return AnimatedContainer(
      duration: AppDuration.normal,
      curve: Curves.ease,
      width: width,
      color: colors.bgSidebar,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s2,
        vertical: AppSpacing.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(collapsed: collapsed),
          const SizedBox(height: AppSpacing.s4),
          for (int i = 0; i < navDestinations.length; i++)
            if (navDestinations[i].route != '/library')
              _NavTile(
                icon: navDestinations[i].icon,
                selectedIcon: navDestinations[i].selectedIcon,
                label: navDestinations[i].label,
                collapsed: collapsed,
                selected: navigationShell.currentIndex == i,
                onTap: () => navigationShell.goBranch(
                  i,
                  initialLocation: i == navigationShell.currentIndex,
                ),
              ),
          const Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.s2,
              vertical: AppSpacing.s3,
            ),
            child: Divider(height: 1),
          ),
          if (!collapsed)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s2,
                0,
                AppSpacing.s1,
                AppSpacing.s2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '我的歌单',
                      style: AppTypography.overline.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                  const _RefreshPlaylistButton(collapsed: false),
                  Tooltip(
                    message: '恢复隐藏的歌单',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      iconSize: 18,
                      onPressed: () => context.push('/hidden-folders'),
                      icon: Icon(
                        Icons.restore_from_trash_outlined,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: auth.isSignedIn ? '新建歌单' : '登录同步',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      iconSize: 18,
                      onPressed: onCreatePlaylist,
                      icon: Icon(
                        auth.isSignedIn
                            ? Icons.add_rounded
                            : Icons.login_rounded,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s2),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _RefreshPlaylistButton(collapsed: true),
                    Tooltip(
                      message: auth.isSignedIn ? '新建歌单' : '登录同步',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        iconSize: 18,
                        onPressed: onCreatePlaylist,
                        icon: Icon(
                          auth.isSignedIn
                              ? Icons.add_rounded
                              : Icons.login_rounded,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _PlaylistTile(
                  title: '最近播放',
                  subtitle: '${library.recentHistory.length} 首',
                  seed: 12,
                  collapsed: collapsed,
                  selected:
                      library.selectedFolderId == null &&
                      navigationShell.currentIndex == 2,
                  onTap: () {
                    libraryNotifier.selectRecent();
                    navigationShell.goBranch(2);
                  },
                ),
                _PlaylistTile(
                  title: '我的下载',
                  subtitle: '${downloads.completedTasks.length} 首',
                  seed: 18,
                  collapsed: collapsed,
                  selected:
                      library.selectedFolderId == libraryDownloadsPlaylistId &&
                      navigationShell.currentIndex == 2,
                  onTap: () {
                    libraryNotifier.selectDownloads();
                    navigationShell.goBranch(2);
                  },
                ),
                for (final folder in folders)
                  _PlaylistTile(
                    title: folder.title,
                    subtitle: folder.subtitle,
                    seed: folder.gradientSeed,
                    collapsed: collapsed,
                    selected:
                        _folderId(folder) == library.selectedFolderId &&
                        navigationShell.currentIndex == 2,
                    onTap: () {
                      final id = _folderId(folder);
                      if (id != null) {
                        libraryNotifier.selectFolder(id);
                      }
                      navigationShell.goBranch(2);
                    },
                    onHide: _folderId(folder) == null
                        ? null
                        : () => unawaited(_hideFolder(context, ref, folder)),
                  ),
              ],
            ),
          ),
          if (library.errorMessage != null && !collapsed)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s2),
              child: Text(
                library.errorMessage!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.caption.copyWith(color: colors.error),
              ),
            ),
        ],
      ),
    );
  }

  int? _folderId(CardItem folder) => int.tryParse(folder.id);

  Future<void> _hideFolder(
    BuildContext context,
    WidgetRef ref,
    CardItem folder,
  ) async {
    final mediaId = _folderId(folder);
    if (mediaId == null) return;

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
            '只会在 BiliTune 中隐藏「${folder.title}」，不会删除 B 站账号里的收藏夹。',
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
    if (confirmed != true || !context.mounted) return;

    await ref.read(libraryProvider.notifier).hideFavoriteFolder(mediaId);
    if (!context.mounted) return;
    final colors = context.colors;
    showAppToast(
      context,
      message: '已在 BiliTune 中隐藏「${folder.title}」',
      icon: Icons.visibility_off_rounded,
      accentColor: colors.info,
      actionLabel: '撤销',
      onAction: () => unawaited(
        ref.read(libraryProvider.notifier).unhideFavoriteFolder(mediaId),
      ),
    );
  }
}

/// 歌单刷新按钮：复用 LibraryNotifier.refresh()，刷新期间显示进度圈。
class _RefreshPlaylistButton extends ConsumerStatefulWidget {
  const _RefreshPlaylistButton({required this.collapsed});

  final bool collapsed;

  @override
  ConsumerState<_RefreshPlaylistButton> createState() =>
      _RefreshPlaylistButtonState();
}

class _RefreshPlaylistButtonState extends ConsumerState<_RefreshPlaylistButton> {
  bool _isRefreshing = false;

  Future<void> _onRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    await ref.read(libraryProvider.notifier).refresh();
    if (mounted) setState(() => _isRefreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final constraint = widget.collapsed ? 28.0 : 24.0;
    return Tooltip(
      message: '刷新同步歌单',
      child: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(minWidth: constraint, minHeight: constraint),
        iconSize: 18,
        onPressed: _isRefreshing ? null : _onRefresh,
        icon: _isRefreshing
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.textSecondary,
                ),
              )
            : Icon(
                Icons.sync_rounded,
                size: 18,
                color: colors.textSecondary,
              ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s2),
      child: Row(
        mainAxisAlignment: collapsed
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Icon(Icons.graphic_eq_rounded, color: colors.brand, size: 26),
          if (!collapsed) ...[
            const SizedBox(width: AppSpacing.s2),
            Text(
              'BiliTune',
              style: AppTypography.titleS.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
          ],
          if (!collapsed)
            _IconBtn(
              icon: Icons.menu_open_rounded,
              onTap: () => ref.read(sidebarCollapsedProvider.notifier).toggle(),
            ),
        ],
      ),
    );
  }
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = widget.selected ? colors.textPrimary : colors.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppDuration.fast,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s3,
            vertical: AppSpacing.s3,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.bgActive
                : (_hover ? colors.bgHighlight : Colors.transparent),
            borderRadius: AppRadius.smAll,
          ),
          child: Row(
            mainAxisAlignment: widget.collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                widget.selected ? widget.selectedIcon : widget.icon,
                color: fg,
                size: 22,
              ),
              if (!widget.collapsed) ...[
                const SizedBox(width: AppSpacing.s3),
                Text(
                  widget.label,
                  style: AppTypography.body.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistTile extends StatefulWidget {
  const _PlaylistTile({
    required this.title,
    required this.subtitle,
    required this.seed,
    required this.collapsed,
    required this.selected,
    required this.onTap,
    this.onHide,
  });

  final String title;
  final String subtitle;
  final int seed;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onHide;

  @override
  State<_PlaylistTile> createState() => _PlaylistTileState();
}

class _PlaylistTileState extends State<_PlaylistTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hue = (widget.seed * 47) % 360;
    final c1 = HSLColor.fromAHSL(1, hue.toDouble(), 0.5, 0.42).toColor();
    final c2 = HSLColor.fromAHSL(1, (hue + 35) % 360, 0.55, 0.26).toColor();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.all(AppSpacing.s2),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.bgActive
                : (_hover ? colors.bgHighlight : Colors.transparent),
            borderRadius: AppRadius.smAll,
          ),
          child: Row(
            mainAxisAlignment: widget.collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: AppRadius.smAll,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c1, c2],
                  ),
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  size: 18,
                  color: colors.onBrand.withValues(alpha: 0.6),
                ),
              ),
              if (!widget.collapsed) ...[
                const SizedBox(width: AppSpacing.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body.copyWith(
                          color: colors.textPrimary,
                          fontWeight: widget.selected
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // 隐藏按钮常显：与移动端保持一致。侧边栏父级是 GestureDetector，
              // 必须吞掉点击，避免点隐藏时冒泡触发 selectFolder + goBranch。
              if (!widget.collapsed && widget.onHide != null) ...[
                const SizedBox(width: AppSpacing.s1),
                GestureDetector(
                  onTap: () {},
                  child: Tooltip(
                    message: '在 BiliTune 中隐藏',
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 24,
                        minHeight: 24,
                      ),
                      iconSize: 18,
                      onPressed: widget.onHide,
                      icon: Icon(
                        Icons.visibility_off_outlined,
                        size: 18,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      iconSize: 20,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: context.colors.textSecondary),
    );
  }
}
