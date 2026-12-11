import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/models.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/brand_button.dart';
import '../../shared/widgets/cover_image.dart';
import '../../state/providers.dart';

/// 隐藏歌单恢复页：本地只保存隐藏的 mediaId，标题/封面需要联网向 B 站
/// 重新拉取当前账号的全部收藏夹后取交集。支持单条恢复、多选批量恢复，
/// 以及清理在 B 站已被删除或换号后失效的隐藏记录。
class HiddenFoldersPage extends ConsumerStatefulWidget {
  const HiddenFoldersPage({super.key});

  @override
  ConsumerState<HiddenFoldersPage> createState() => _HiddenFoldersPageState();
}

class _HiddenFoldersPageState extends ConsumerState<HiddenFoldersPage> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  HiddenFoldersResult? _result;
  final Set<int> _selected = <int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref.read(libraryProvider.notifier).loadHiddenFolders();
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
        // 默认全选可见歌单，方便直接批量恢复；失效项不参与选择。
        _selected
          ..clear()
          ..addAll(result.folders.map((folder) => folder.mediaId));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _restore(List<int> ids) async {
    if (ids.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(libraryProvider.notifier).unhideFavoriteFolders(ids);
      if (!mounted) return;
      showAppToast(
        context,
        message: '已恢复 ${ids.length} 个歌单',
        icon: Icons.restore_rounded,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        message: '恢复失败：$error',
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeMissing(int mediaId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(libraryProvider.notifier).unhideFavoriteFolders(<int>[mediaId]);
      if (!mounted) return;
      showAppToast(context, message: '已移除失效记录', icon: Icons.delete_outline_rounded);
      await _load();
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, message: '移除失败：$error', icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggle(int mediaId, bool? value) {
    setState(() {
      if (value == true) {
        _selected.add(mediaId);
      } else {
        _selected.remove(mediaId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final pad = width >= AppLayout.desktopBreakpoint
        ? AppSpacing.s6
        : AppSpacing.s4;
    final result = _result;
    final folders = result?.folders ?? const <BiliFavoriteFolder>[];
    final missingIds = result?.missingIds ?? const <int>[];
    final allSelected = folders.isNotEmpty && _selected.length == folders.length;

    return Scaffold(
      backgroundColor: colors.bgBase,
      appBar: AppBar(
        backgroundColor: colors.bgBase,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        title: Text(
          '恢复隐藏的歌单',
          style: AppTypography.titleM.copyWith(color: colors.textPrimary),
        ),
        actions: [
          IconButton(
            tooltip: '重新加载',
            onPressed: _busy ? null : _load,
            icon: Icon(Icons.refresh_rounded, color: colors.textSecondary),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, AppSpacing.s4, pad, AppSpacing.s12),
          children: [
            Text(
              '隐藏的歌单仅在本机记录 ID，需要从 B 站重新获取名称与封面。'
              '恢复后歌单会重新出现在「我的歌单」中。',
              style: AppTypography.caption.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.s5),
            if (_loading) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: AppSpacing.s4),
            ],
            if (_error != null) ...[
              Text(
                '加载失败：$_error',
                style: AppTypography.caption.copyWith(color: colors.error),
              ),
              const SizedBox(height: AppSpacing.s3),
              BrandButton(
                label: '重试',
                icon: Icons.refresh_rounded,
                onTap: _load,
              ),
              const SizedBox(height: AppSpacing.s4),
            ],
            if (!_loading && _error == null && result != null) ...[
              if (folders.isEmpty && missingIds.isEmpty)
                _EmptyHint(
                  icon: Icons.visibility_off_outlined,
                  title: '没有隐藏的歌单',
                  subtitle: '在「我的歌单」里隐藏的收藏夹会出现在这里。',
                )
              else ...[
                if (folders.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '可恢复 (${folders.length})',
                          style: AppTypography.titleS.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                if (allSelected) {
                                  _selected.clear();
                                } else {
                                  _selected.addAll(
                                    folders.map((folder) => folder.mediaId),
                                  );
                                }
                              }),
                        child: Text(allSelected ? '取消全选' : '全选'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  for (final folder in folders)
                    _HiddenFolderTile(
                      folder: folder,
                      selected: _selected.contains(folder.mediaId),
                      busy: _busy,
                      onToggle: (value) => _toggle(folder.mediaId, value),
                      onRestore: () => _restore(<int>[folder.mediaId]),
                    ),
                  const SizedBox(height: AppSpacing.s5),
                  Row(
                    children: [
                      Expanded(
                        child: BrandButton(
                          label: '恢复选中 (${_selected.length})',
                          icon: Icons.restore_rounded,
                          variant: BiliButtonVariant.secondary,
                          onTap: _busy || _selected.isEmpty
                              ? null
                              : () => _restore(_selected.toList(growable: false)),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s3),
                      Expanded(
                        child: BrandButton(
                          label: '全部恢复',
                          icon: Icons.select_all_rounded,
                          onTap: _busy
                              ? null
                              : () => _restore(
                                  folders
                                      .map((folder) => folder.mediaId)
                                      .toList(growable: false),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (missingIds.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.s6),
                  Text(
                    '失效记录 (${missingIds.length})',
                    style: AppTypography.titleS.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s2),
                  Text(
                    '这些歌单在 B 站已删除、或属于其他账号，无法恢复名称，只能移除本机记录。',
                    style: AppTypography.caption.copyWith(color: colors.textTertiary),
                  ),
                  const SizedBox(height: AppSpacing.s3),
                  for (final id in missingIds)
                    _MissingFolderTile(
                      mediaId: id,
                      busy: _busy,
                      onRemove: () => _removeMissing(id),
                    ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _HiddenFolderTile extends StatelessWidget {
  const _HiddenFolderTile({
    required this.folder,
    required this.selected,
    required this.busy,
    required this.onToggle,
    required this.onRestore,
  });

  final BiliFavoriteFolder folder;
  final bool selected;
  final bool busy;
  final void Function(bool? value) onToggle;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s3,
        vertical: AppSpacing.s2,
      ),
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Checkbox(
            value: selected,
            onChanged: busy ? null : onToggle,
            activeColor: colors.brand,
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: CoverImage(
              url: folder.coverUrl,
              gradientSeed: folder.gradientSeed,
            ),
          ),
          const SizedBox(width: AppSpacing.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  folder.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${folder.mediaCount} 首${folder.isPublic ? '' : ' · 私密'}',
                  style: AppTypography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s2),
          TextButton(
            onPressed: busy ? null : onRestore,
            child: const Text('恢复'),
          ),
        ],
      ),
    );
  }
}

class _MissingFolderTile extends StatelessWidget {
  const _MissingFolderTile({
    required this.mediaId,
    required this.busy,
    required this.onRemove,
  });

  final int mediaId;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s2),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s4,
        vertical: AppSpacing.s3,
      ),
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Icon(Icons.help_outline_rounded, color: colors.textTertiary),
          const SizedBox(width: AppSpacing.s3),
          Expanded(
            child: Text(
              '未知歌单 (ID: $mediaId)',
              style: AppTypography.body.copyWith(color: colors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: busy ? null : onRemove,
            child: const Text('移除记录'),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.s6),
      decoration: BoxDecoration(
        color: colors.bgElevated,
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: colors.textTertiary),
          const SizedBox(height: AppSpacing.s3),
          Text(
            title,
            style: AppTypography.body.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.s2),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}
