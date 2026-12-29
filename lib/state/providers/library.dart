part of '../providers.dart';

@immutable
class HiddenFoldersResult {
  const HiddenFoldersResult({
    required this.folders,
    required this.missingIds,
  });

  final List<BiliFavoriteFolder> folders;
  final List<int> missingIds;

  bool get isEmpty => folders.isEmpty && missingIds.isEmpty;
}

@immutable
class LibraryState {
  const LibraryState({
    this.folders = const <BiliFavoriteFolder>[],
    this.selectedFolderId,
    this.selectedFolderTracks = const <Track>[],
    this.recentHistory = const <Track>[],
    this.trackKeyword = '',
    this.isLoading = false,
    this.errorMessage,
  });

  final List<BiliFavoriteFolder> folders;
  final int? selectedFolderId;
  final List<Track> selectedFolderTracks;
  final List<Track> recentHistory;
  final String trackKeyword;
  final bool isLoading;
  final String? errorMessage;

  BiliFavoriteFolder? get selectedFolder =>
      folders.cast<BiliFavoriteFolder?>().firstWhere(
        (folder) => folder?.mediaId == selectedFolderId,
        orElse: () => null,
      );

  LibraryState copyWith({
    List<BiliFavoriteFolder>? folders,
    Object? selectedFolderId = _unset,
    List<Track>? selectedFolderTracks,
    List<Track>? recentHistory,
    String? trackKeyword,
    bool? isLoading,
    Object? errorMessage = _unset,
  }) {
    return LibraryState(
      folders: folders ?? this.folders,
      selectedFolderId: identical(selectedFolderId, _unset)
          ? this.selectedFolderId
          : selectedFolderId as int?,
      selectedFolderTracks: selectedFolderTracks ?? this.selectedFolderTracks,
      recentHistory: recentHistory ?? this.recentHistory,
      trackKeyword: trackKeyword ?? this.trackKeyword,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class LibraryNotifier extends Notifier<LibraryState> {
  bool _bootstrapped = false;
  bool? _lastSignedIn;
  int? _loadingFolderId;
  Future<void>? _loadingFolderFuture;

  @override
  LibraryState build() {
    ref.listen<PlaybackSettings>(playbackSettingsProvider, (previous, next) {
      if (previous?.historyLimit != next.historyLimit) {
        unawaited(_trimPlaybackHistory(next.historyLimit));
      }
    });
    final signedIn = ref.watch(
      authProvider.select((state) => state.isSignedIn),
    );
    if (_lastSignedIn != signedIn) {
      _lastSignedIn = signedIn;
      _bootstrapped = false;
    }

    if (!_bootstrapped && !_skipNetworkBootstrap) {
      _bootstrapped = true;
      // 必须等 build() 返回初始 state 后再跑 _bootstrap：它第一行会读 state，
      // 若此刻同步进入，切 tab 触发的 playback 重建会在同一 microtask 循环里
      // ref.read(libraryProvider.notifier)，导致读到未初始化的 provider 而抛异常。
      unawaited(Future<void>.microtask(() => _bootstrap()));
    }

    return const LibraryState();
  }

  Future<void> _bootstrap({bool preserveSelection = false}) async {
    final previousFolderId = state.selectedFolderId;
    final previousKeyword = state.trackKeyword;
    state = LibraryState(
      isLoading: true,
      trackKeyword: preserveSelection ? previousKeyword : '',
    );
    try {
      final auth = ref.read(authProvider);
      final repository = ref.read(biliMusicRepositoryProvider);
      final local = ref.read(appLocalStoreProvider);
      final credential = auth.credential;
      final mid = credential?.mid ?? auth.account?.mid;
      final hiddenFolderIds = (await local.readHiddenFolderIds()).toSet();

      final syncedFolders = mid == null
          ? const <BiliFavoriteFolder>[]
          : await repository.favoriteFolders(mid);
      final folders = syncedFolders
          .where((folder) => !hiddenFolderIds.contains(folder.mediaId))
          .toList(growable: false);
      final recentHistory = await local.readPlaybackHistory();
      final limit = ref.read(playbackSettingsProvider).historyLimit;
      final trimmedHistory = recentHistory.take(limit).toList(growable: false);
      if (trimmedHistory.length != recentHistory.length) {
        await local.savePlaybackHistory(trimmedHistory);
      }

      // 下拉刷新时保留当前选中的歌单；若该歌单已被远端移除则回退到最近播放。
      int? selectedFolderId;
      List<Track> selectedFolderTracks = const <Track>[];
      if (preserveSelection && previousFolderId != null) {
        final stillExists =
            previousFolderId == libraryDownloadsPlaylistId ||
            folders.any((folder) => folder.mediaId == previousFolderId);
        if (stillExists) {
          selectedFolderId = previousFolderId;
          if (previousFolderId != libraryDownloadsPlaylistId) {
            selectedFolderTracks = await repository.favoriteFolderTracks(
              previousFolderId,
              keyword: previousKeyword.trim().isEmpty
                  ? null
                  : previousKeyword.trim(),
            );
            if (previousKeyword.trim().isEmpty) {
              unawaited(
                local.saveFolderTracksCache(
                  previousFolderId,
                  selectedFolderTracks,
                ),
              );
            }
          }
        }
      }

      state = state.copyWith(
        folders: folders,
        selectedFolderId: selectedFolderId,
        selectedFolderTracks: selectedFolderTracks,
        recentHistory: trimmedHistory,
        isLoading: false,
        errorMessage: null,
      );
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  Future<void> _trimPlaybackHistory(int limit) async {
    final local = ref.read(appLocalStoreProvider);
    final history = await local.readPlaybackHistory();
    final trimmed = history.take(limit).toList(growable: false);
    if (trimmed.length != history.length) {
      await local.savePlaybackHistory(trimmed);
    }
    if (state.recentHistory.length != trimmed.length) {
      state = state.copyWith(recentHistory: trimmed);
    } else if (trimmed.isNotEmpty &&
        state.recentHistory.isNotEmpty &&
        state.recentHistory.first.id == trimmed.first.id) {
      state = state.copyWith(recentHistory: trimmed);
    }
  }

  Future<void> selectFolder(int mediaId) {
    if (mediaId == libraryDownloadsPlaylistId) {
      selectDownloads();
      return Future<void>.value();
    }
    // 列表页点击与详情页 initState 兜底可能在短时间重复触发同一歌单，
    // 合并进行中的请求，避免重复翻页拉取。
    final active = _loadingFolderFuture;
    if (active != null && _loadingFolderId == mediaId) return active;
    final future = _selectFolder(mediaId);
    _loadingFolderId = mediaId;
    _loadingFolderFuture = future;
    return future.whenComplete(() {
      if (identical(_loadingFolderFuture, future)) {
        _loadingFolderId = null;
        _loadingFolderFuture = null;
      }
    });
  }

  Future<void> _selectFolder(int mediaId) async {
    state = state.copyWith(
      selectedFolderId: mediaId,
      trackKeyword: '',
      isLoading: true,
      errorMessage: null,
    );
    final local = ref.read(appLocalStoreProvider);
    List<Track>? cached;
    try {
      cached = await local.readFolderTracksCache(mediaId);
    } catch (_) {}
    // 先用本地缓存秒开，再后台拉最新全量歌曲刷新（stale-while-revalidate）。
    if (cached != null &&
        cached.isNotEmpty &&
        state.selectedFolderId == mediaId) {
      state = state.copyWith(selectedFolderTracks: cached);
    }
    try {
      final tracks = await ref
          .read(biliMusicRepositoryProvider)
          .favoriteFolderTracks(mediaId);
      if (state.selectedFolderId == mediaId) {
        state = state.copyWith(
          selectedFolderTracks: tracks,
          isLoading: false,
          errorMessage: null,
        );
      }
      unawaited(local.saveFolderTracksCache(mediaId, tracks));
    } catch (error) {
      if (state.selectedFolderId == mediaId) {
        state = state.copyWith(
          selectedFolderTracks: cached ?? state.selectedFolderTracks,
          isLoading: false,
          errorMessage: error.toString(),
        );
      }
    }
  }

  void selectRecent() {
    state = state.copyWith(
      selectedFolderId: null,
      selectedFolderTracks: const <Track>[],
      trackKeyword: '',
      errorMessage: null,
    );
  }

  void selectDownloads() {
    state = state.copyWith(
      selectedFolderId: libraryDownloadsPlaylistId,
      selectedFolderTracks: const <Track>[],
      trackKeyword: '',
      errorMessage: null,
    );
  }

  Future<void> searchSelectedTracks(String keyword) async {
    final trimmed = keyword.trim();
    final mediaId = state.selectedFolderId;

    if (mediaId == null || mediaId == libraryDownloadsPlaylistId) {
      state = state.copyWith(trackKeyword: trimmed, errorMessage: null);
      return;
    }

    state = state.copyWith(
      trackKeyword: trimmed,
      isLoading: true,
      errorMessage: null,
    );

    try {
      final tracks = await ref
          .read(biliMusicRepositoryProvider)
          .favoriteFolderTracks(
            mediaId,
            keyword: trimmed.isEmpty ? null : trimmed,
          );
      state = state.copyWith(selectedFolderTracks: tracks, isLoading: false);
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  Future<void> refresh() async {
    _bootstrapped = false;
    await _bootstrap(preserveSelection: true);
  }

  Future<void> createFavoriteFolder({
    required String title,
    String intro = '',
    bool isPrivate = false,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await ref
          .read(biliMusicRepositoryProvider)
          .createFavoriteFolder(
            title: trimmed,
            intro: intro.trim(),
            isPrivate: isPrivate,
          );
      await _bootstrap();
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  Future<void> addTrackToFavoriteFolder(Track track, int mediaId) async {
    state = state.copyWith(errorMessage: null);
    try {
      await ref
          .read(biliMusicRepositoryProvider)
          .addTrackToFavoriteFolder(track: track, mediaId: mediaId);
      if (state.selectedFolderId == mediaId) {
        final tracks = await ref
            .read(biliMusicRepositoryProvider)
            .favoriteFolderTracks(mediaId);
        state = state.copyWith(selectedFolderTracks: tracks);
        unawaited(
          ref.read(appLocalStoreProvider).saveFolderTracksCache(mediaId, tracks),
        );
      }
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  Future<void> removeTrackFromFavoriteFolder(Track track, int mediaId) async {
    state = state.copyWith(errorMessage: null);
    try {
      await ref
          .read(biliMusicRepositoryProvider)
          .removeTrackFromFavoriteFolder(track: track, mediaId: mediaId);
      // 取消收藏后，该曲的长期缓存降级为 30 天临时缓存，文件继续可用。
      unawaited(
        ref.read(audioCacheProvider.notifier).demoteToTemporary(track),
      );
      if (state.selectedFolderId == mediaId) {
        final tracks = await ref
            .read(biliMusicRepositoryProvider)
            .favoriteFolderTracks(mediaId);
        state = state.copyWith(selectedFolderTracks: tracks);
        unawaited(
          ref.read(appLocalStoreProvider).saveFolderTracksCache(mediaId, tracks),
        );
      }
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  /// 批量取消收藏：成功后逐首把歌单长期缓存降级为临时缓存，与单条移除一致。
  Future<int> removeTracksFromFavoriteFolder(
    List<Track> tracks,
    int mediaId,
  ) async {
    if (tracks.isEmpty) return 0;
    state = state.copyWith(errorMessage: null);
    try {
      final count = await ref
          .read(biliMusicRepositoryProvider)
          .removeTracksFromFavoriteFolder(tracks: tracks, mediaId: mediaId);
      _demoteTracksToTemporary(tracks);
      await _reloadAfterFavoriteMutation(mediaId);
      return count;
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  /// 批量移动到其他歌单：源歌单中不再存在，缓存按取消收藏语义降级。
  Future<int> moveTracksToFavoriteFolder(
    List<Track> tracks,
    int srcMediaId,
    int tarMediaId,
  ) async {
    if (tracks.isEmpty) return 0;
    final mid = _requireMid();
    state = state.copyWith(errorMessage: null);
    try {
      final count = await ref
          .read(biliMusicRepositoryProvider)
          .moveTracksBetweenFavoriteFolders(
            tracks: tracks,
            mid: mid,
            srcMediaId: srcMediaId,
            tarMediaId: tarMediaId,
          );
      _demoteTracksToTemporary(tracks);
      await _reloadAfterFavoriteMutation(srcMediaId);
      return count;
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  /// 批量复制到其他歌单：源歌单收藏不变，长期缓存保持。
  Future<int> copyTracksToFavoriteFolder(
    List<Track> tracks,
    int srcMediaId,
    int tarMediaId,
  ) async {
    if (tracks.isEmpty) return 0;
    final mid = _requireMid();
    state = state.copyWith(errorMessage: null);
    try {
      final count = await ref
          .read(biliMusicRepositoryProvider)
          .copyTracksBetweenFavoriteFolders(
            tracks: tracks,
            mid: mid,
            srcMediaId: srcMediaId,
            tarMediaId: tarMediaId,
          );
      await _reloadAfterFavoriteMutation(srcMediaId);
      return count;
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
      rethrow;
    }
  }

  int? _currentMid() {
    final auth = ref.read(authProvider);
    return auth.credential?.mid ?? auth.account?.mid;
  }

  int _requireMid() {
    final mid = _currentMid();
    if (mid == null) {
      throw StateError('请先登录 B 站账号后再操作收藏夹。');
    }
    return mid;
  }

  void _demoteTracksToTemporary(List<Track> tracks) {
    final cache = ref.read(audioCacheProvider.notifier);
    for (final track in tracks) {
      unawaited(cache.demoteToTemporary(track));
    }
  }

  /// 批量操作成功后只刷新受影响的歌单计数与当前详情页列表，
  /// 不走 _bootstrap 重置整个 state，避免详情页闪回默认歌单。
  Future<void> _reloadAfterFavoriteMutation(int changedMediaId) async {
    final local = ref.read(appLocalStoreProvider);
    final repository = ref.read(biliMusicRepositoryProvider);
    try {
      final mid = _currentMid();
      if (mid != null) {
        final hidden = (await local.readHiddenFolderIds()).toSet();
        final synced = await repository.favoriteFolders(mid);
        final folders = synced
            .where((folder) => !hidden.contains(folder.mediaId))
            .toList(growable: false);
        state = state.copyWith(folders: folders);
      }
      final selectedId = state.selectedFolderId;
      if (selectedId != null &&
          selectedId == changedMediaId &&
          selectedId != libraryDownloadsPlaylistId) {
        final keyword = state.trackKeyword.trim();
        final tracks = await repository.favoriteFolderTracks(
          selectedId,
          keyword: keyword.isEmpty ? null : keyword,
        );
        if (state.selectedFolderId == selectedId) {
          state = state.copyWith(selectedFolderTracks: tracks);
          if (keyword.isEmpty) {
            unawaited(local.saveFolderTracksCache(selectedId, tracks));
          }
        }
      }
    } catch (error) {
      state = state.copyWith(
        errorMessage: '操作已完成，但刷新歌单失败：$error',
      );
    }
  }

  Future<void> recordPlayback(Track track) async {
    final local = ref.read(appLocalStoreProvider);
    final history = await local.readPlaybackHistory();
    final limit = ref.read(playbackSettingsProvider).historyLimit;
    final next = <Track>[
      track,
      ...history.where((item) => _trackKey(item) != _trackKey(track)),
    ].take(limit).toList(growable: false);
    await local.savePlaybackHistory(next);
    state = state.copyWith(recentHistory: next);
  }

  Future<void> refreshLocalHistory() async {
    final history = await ref.read(appLocalStoreProvider).readPlaybackHistory();
    final limit = ref.read(playbackSettingsProvider).historyLimit;
    final trimmed = history.take(limit).toList(growable: false);
    state = state.copyWith(recentHistory: trimmed);
  }

  Future<void> hideFavoriteFolder(int mediaId) async {
    final local = ref.read(appLocalStoreProvider);
    final hidden = (await local.readHiddenFolderIds()).toSet()..add(mediaId);
    await local.saveHiddenFolderIds(hidden.toList(growable: false)..sort());
    final nextFolders = state.folders
        .where((folder) => folder.mediaId != mediaId)
        .toList(growable: false);
    state = state.copyWith(
      folders: nextFolders,
      selectedFolderId: state.selectedFolderId == mediaId
          ? null
          : state.selectedFolderId,
      selectedFolderTracks: state.selectedFolderId == mediaId
          ? const <Track>[]
          : state.selectedFolderTracks,
      trackKeyword: state.selectedFolderId == mediaId ? '' : state.trackKeyword,
      errorMessage: null,
    );
  }

  Future<void> unhideFavoriteFolder(int mediaId) async {
    await unhideFavoriteFolders(<int>[mediaId]);
  }

  /// 读取隐藏歌单：本地只存了 mediaId，需要向 B 站重新拉取当前账号的全部
  /// 收藏夹，与隐藏 ID 取交集才能拿到标题/封面。已删除或换号的隐藏项会作为
  /// 失效 ID 返回，供 UI 提供「移除记录」而不是错误地当作可恢复歌单。
  Future<HiddenFoldersResult> loadHiddenFolders() async {
    final local = ref.read(appLocalStoreProvider);
    final hiddenIds = (await local.readHiddenFolderIds()).toSet();
    if (hiddenIds.isEmpty) {
      return const HiddenFoldersResult(folders: <BiliFavoriteFolder>[], missingIds: <int>[]);
    }

    final auth = ref.read(authProvider);
    final mid = auth.credential?.mid ?? auth.account?.mid;
    if (mid == null) {
      // 未登录拿不到收藏夹名称，全部按失效处理，仍允许清理记录。
      return HiddenFoldersResult(
        folders: const <BiliFavoriteFolder>[],
        missingIds: hiddenIds.toList(growable: false)..sort(),
      );
    }

    try {
      final all = await ref.read(biliMusicRepositoryProvider).favoriteFolders(mid);
      final byId = <int, BiliFavoriteFolder>{
        for (final folder in all) folder.mediaId: folder,
      };
      final folders = <BiliFavoriteFolder>[];
      final missingIds = <int>[];
      for (final id in hiddenIds) {
        final folder = byId[id];
        if (folder == null) {
          missingIds.add(id);
        } else {
          folders.add(folder);
        }
      }
      folders.sort((a, b) => a.mediaId.compareTo(b.mediaId));
      missingIds.sort();
      return HiddenFoldersResult(
        folders: List<BiliFavoriteFolder>.unmodifiable(folders),
        missingIds: List<int>.unmodifiable(missingIds),
      );
    } catch (_) {
      // 网络失败时不把已隐藏项误标成失效，保留 ID 让下次重试还能恢复。
      rethrow;
    }
  }

  /// 批量恢复：一次写回本地存储并重建一次，避免逐条恢复时反复 _bootstrap
  /// 造成的竞态和无谓网络请求。
  Future<void> unhideFavoriteFolders(List<int> mediaIds) async {
    if (mediaIds.isEmpty) return;
    final local = ref.read(appLocalStoreProvider);
    final hidden = (await local.readHiddenFolderIds()).toSet();
    hidden.removeAll(mediaIds);
    await local.saveHiddenFolderIds(hidden.toList(growable: false)..sort());
    await _bootstrap();
  }

  String _trackKey(Track track) =>
      track.bvid ??
      track.aid?.toString() ??
      track.audioId?.toString() ??
      track.id;
}

final libraryProvider = NotifierProvider<LibraryNotifier, LibraryState>(
  LibraryNotifier.new,
);
