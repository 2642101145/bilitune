part of '../providers.dart';

/// 临时听歌缓存保留 30 天；歌单歌曲标记为长期缓存，不设过期时间。
const audioCacheTtl = Duration(days: 30);
const _audioCacheMaxTempBytes = 800 * 1024 * 1024;
const _audioCacheDirName = 'audio-cache';

/// 一条已落盘的完整音频文件缓存。
@immutable
class AudioCacheEntry {
  const AudioCacheEntry({
    required this.trackKey,
    required this.path,
    required this.size,
    required this.savedAt,
    required this.permanent,
    this.qualityName,
  });

  final String trackKey;
  final String path;
  final int size;
  final DateTime savedAt;
  final bool permanent;
  final String? qualityName;

  DateTime? get expiresAt =>
      permanent ? null : savedAt.add(audioCacheTtl);

  bool isExpiredAt(DateTime now) =>
      !permanent && now.isAfter(expiresAt!);

  bool matchesQuality(String? quality) =>
      qualityName == null || quality == null || qualityName == quality;

  /// 从歌单取消收藏时调用：从长期缓存转为临时缓存，重新起算 30 天。
  AudioCacheEntry asTemporary(DateTime now) =>
      copyWith(permanent: false, savedAt: now);

  AudioCacheEntry copyWith({
    String? path,
    int? size,
    DateTime? savedAt,
    bool? permanent,
    Object? qualityName = _unset,
  }) {
    return AudioCacheEntry(
      trackKey: trackKey,
      path: path ?? this.path,
      size: size ?? this.size,
      savedAt: savedAt ?? this.savedAt,
      permanent: permanent ?? this.permanent,
      qualityName: identical(qualityName, _unset)
          ? this.qualityName
          : qualityName as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'trackKey': trackKey,
        'path': path,
        'size': size,
        'savedAt': savedAt.millisecondsSinceEpoch,
        'permanent': permanent,
        'qualityName': qualityName,
      };

  static AudioCacheEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final trackKey = raw['trackKey']?.toString() ?? '';
    final path = raw['path']?.toString() ?? '';
    final savedAtMs = (raw['savedAt'] as num?)?.toInt();
    if (trackKey.isEmpty || path.isEmpty || savedAtMs == null) return null;
    return AudioCacheEntry(
      trackKey: trackKey,
      path: path,
      size: (raw['size'] as num?)?.toInt() ?? 0,
      savedAt: DateTime.fromMillisecondsSinceEpoch(savedAtMs),
      permanent: raw['permanent'] == true,
      qualityName: raw['qualityName']?.toString(),
    );
  }
}

@immutable
class AudioCacheState {
  const AudioCacheState({this.entries = const <String, AudioCacheEntry>{}});

  final Map<String, AudioCacheEntry> entries;

  AudioCacheState copyWith(Map<String, AudioCacheEntry> entries) =>
      AudioCacheState(entries: entries);

  int get totalBytes => entries.values.fold(0, (sum, e) => sum + e.size);

  int get permanentCount => entries.values.where((e) => e.permanent).length;
}

/// 听歌自动缓存服务：播放时后台落盘完整音频文件，重复播放/下载零流量。
///
/// 与 mpv 的 `cache-on-disk` 分块缓存隔离，放在 `BiliTune/audio-cache` 子目录，
/// 由 `cache.audio.v1` 索引管理 30 天临时缓存与歌单长期缓存。
class AudioCacheNotifier extends Notifier<AudioCacheState> {
  bool _bootstrapped = false;
  String? _lastRequestedKey;
  final _cancels = <String, CancelToken>{};
  Future<void> _queue = Future<void>.value();

  @override
  AudioCacheState build() {
    if (!_bootstrapped && !_skipNetworkBootstrap) {
      _bootstrapped = true;
      unawaited(Future<void>.microtask(_bootstrap));
    }
    return const AudioCacheState();
  }

  Future<Directory> _cacheDirectory() async {
    final base = await _managedCacheDirectory();
    final directory = Directory(_pathJoin(base.path, _audioCacheDirName));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<void> _bootstrap() async {
    try {
      final local = ref.read(appLocalStoreProvider);
      final raw = await local.readAudioCache();
      final now = DateTime.now();
      final entries = <String, AudioCacheEntry>{};
      for (final item in raw.entries) {
        final entry = AudioCacheEntry.fromJson(item.value);
        if (entry == null || entry.trackKey != item.key) continue;
        if (entry.isExpiredAt(now)) continue;
        if (!File(entry.path).existsSync()) continue;
        entries[item.key] = entry;
      }
      final cleaned = await _trimByQuota(entries, now);
      // 启动期间若已有新缓存落盘，以当前内存状态为准，避免旧快照覆盖。
      for (final live in state.entries.entries) {
        cleaned[live.key] = live.value;
      }
      await local.saveAudioCache(
        cleaned.map((key, value) => MapEntry(key, value.toJson())),
      );
      state = AudioCacheState(entries: cleaned);
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      await ref.read(appLocalStoreProvider).saveAudioCache(
            state.entries.map((key, value) => MapEntry(key, value.toJson())),
          );
    } catch (_) {}
  }

  /// 命中缓存且文件存在、未过期、音质匹配时返回本地路径。
  Future<String?> cachedPathFor(
    Track track, {
    required String qualityName,
  }) async {
    final key = downloadTrackKey(track);
    if (key == null) return null;
    final entry = state.entries[key];
    if (entry == null) return null;
    final now = DateTime.now();
    if (entry.isExpiredAt(now) || !entry.matchesQuality(qualityName)) {
      return null;
    }
    if (!File(entry.path).existsSync()) {
      final entries = Map<String, AudioCacheEntry>.from(state.entries)
        ..remove(key);
      state = AudioCacheState(entries: entries);
      unawaited(_persist());
      return null;
    }
    // 临时缓存按最近一次收听续期，避免经常听的歌 30 天后被清掉。
    if (!entry.permanent &&
        now.difference(entry.savedAt) > const Duration(hours: 1)) {
      final entries = Map<String, AudioCacheEntry>.from(state.entries)
        ..[key] = entry.copyWith(savedAt: now);
      state = AudioCacheState(entries: entries);
      unawaited(_persist());
    }
    return entry.path;
  }

  /// 播放命中长期缓存的歌单曲目时，即使从搜索页点播，也保持长期有效。
  bool isPermanent(Track track) {
    final key = downloadTrackKey(track);
    if (key == null) return false;
    return state.entries[key]?.permanent ?? false;
  }

  /// 歌曲从歌单取消收藏后，长期缓存降级为 30 天临时缓存（文件保留不删）。
  Future<void> demoteToTemporary(Track track) async {
    final key = downloadTrackKey(track);
    if (key == null) return;
    final entry = state.entries[key];
    if (entry == null || !entry.permanent) return;
    final entries = Map<String, AudioCacheEntry>.from(state.entries)
      ..[key] = entry.asTemporary(DateTime.now());
    state = AudioCacheState(entries: entries);
    await _persist();
  }

  /// 切歌时取消上一首未完成的后台缓存下载，避免快切浪费流量。
  void cancelExcept(String? keepKey) {
    _lastRequestedKey = keepKey;
    for (final entry in _cancels.entries.toList(growable: false)) {
      if (entry.key == keepKey) continue;
      if (!entry.value.isCancelled) {
        entry.value.cancel('track changed');
      }
    }
  }

  /// 后台缓存一首歌。失败静默，绝不影响正在进行的播放。
  Future<void> cacheSource(
    Track track,
    BiliPlaybackSource source, {
    required bool permanent,
    required String qualityName,
  }) async {
    final key = downloadTrackKey(track);
    if (key == null || _skipNetworkBootstrap) return;
    if (!source.url.startsWith('http')) return;
    _lastRequestedKey ??= key;
    if (key != _lastRequestedKey) return;

    Future<void> runTask() async {
      // 排队期间用户又切歌：直接跳过，不产生多余流量。
      if (key != _lastRequestedKey) return;
      final existing = state.entries[key];
      final now = DateTime.now();
      if (existing != null &&
          existing.matchesQuality(qualityName) &&
          !existing.isExpiredAt(now) &&
          File(existing.path).existsSync()) {
        if (permanent && !existing.permanent) {
          await _upsert(
            existing.copyWith(permanent: true),
            removeOldFile: false,
          );
        }
        return;
      }
      // 音质变化或缓存失效时，新文件落盘后会删除旧文件。
      final directory = await _cacheDirectory();
      final fileName = _audioCacheFileName(track, source);
      final targetPath = _pathJoin(directory.path, fileName);
      final tempPath = '$targetPath.tmp';
      final token = CancelToken();
      _cancels[key] = token;

      try {
        final tempFile = File(tempPath);
        if (tempFile.existsSync()) await tempFile.delete();
        await ref.read(biliDioProvider).download(
              source.url,
              tempPath,
              cancelToken: token,
              options: Options(
                headers: const <String, String>{
                  'User-Agent': biliUserAgent,
                  'Referer': biliReferer,
                  'Origin': 'https://www.bilibili.com',
                },
                receiveTimeout: const Duration(minutes: 5),
              ),
            );
        if (token.isCancelled) return;
        if (!await tempFile.exists() || await tempFile.length() <= 0) return;
        final targetFile = File(targetPath);
        if (targetFile.existsSync()) await targetFile.delete();
        await tempFile.rename(targetPath);
        final size = await targetFile.length();
        await _upsert(
          AudioCacheEntry(
            trackKey: key,
            path: targetPath,
            size: size,
            savedAt: DateTime.now(),
            permanent: permanent || (existing?.permanent ?? false),
            qualityName: qualityName,
          ),
          removeOldPath:
              existing != null && existing.path != targetPath ? existing.path : null,
        );
      } catch (_) {
        try {
          if (File(tempPath).existsSync()) await File(tempPath).delete();
        } catch (_) {}
      } finally {
        _cancels.remove(key);
      }
    }

    // 串行缓存，避免与在线播放争抢带宽导致 M3X 卡顿。
    final previous = _queue;
    final current = previous.then<void>((_) => runTask());
    _queue = current.then<void>((_) {}, onError: (Object _) {});
    return current;
  }

  Future<void> _upsert(
    AudioCacheEntry entry, {
    bool removeOldFile = true,
    String? removeOldPath,
  }) async {
    final entries = Map<String, AudioCacheEntry>.from(state.entries);
    final old = entries[entry.trackKey];
    entries[entry.trackKey] = entry;
    state = AudioCacheState(entries: entries);
    await _persist();
    if (removeOldFile && old != null && old.path != entry.path) {
      try {
        if (File(old.path).existsSync()) await File(old.path).delete();
      } catch (_) {}
    }
    if (removeOldPath != null) {
      try {
        if (File(removeOldPath).existsSync()) {
          await File(removeOldPath).delete();
        }
      } catch (_) {}
    }
    final trimmed = await _trimByQuota(entries, DateTime.now());
    if (trimmed.length != entries.length) {
      state = AudioCacheState(entries: trimmed);
      await _persist();
    }
  }

  /// 临时缓存总量超过 800MB 时按最旧访问淘汰；歌单长期缓存不自动删除。
  Future<Map<String, AudioCacheEntry>> _trimByQuota(
    Map<String, AudioCacheEntry> entries,
    DateTime now,
  ) async {
    final temp = entries.entries
        .where((item) => !item.value.permanent)
        .toList(growable: false);
    var tempBytes = temp.fold<int>(0, (sum, item) => sum + item.value.size);
    if (tempBytes <= _audioCacheMaxTempBytes) return entries;

    final removable = temp.toList(growable: false)
      ..sort((a, b) => a.value.savedAt.compareTo(b.value.savedAt));
    final result = Map<String, AudioCacheEntry>.from(entries);
    for (final item in removable) {
      if (tempBytes <= _audioCacheMaxTempBytes) break;
      result.remove(item.key);
      tempBytes -= item.value.size;
      try {
        if (File(item.value.path).existsSync()) {
          await File(item.value.path).delete();
        }
      } catch (_) {}
    }
    return result;
  }

  /// 设置页「清理缓存」：只清 30 天临时缓存，保留歌单长期缓存。
  Future<void> clearTemporary() async {
    for (final token in _cancels.values) {
      if (!token.isCancelled) token.cancel('clear cache');
    }
    final now = DateTime.now();
    final kept = <String, AudioCacheEntry>{};
    for (final entry in state.entries.entries) {
      if (entry.value.permanent && !entry.value.isExpiredAt(now)) {
        kept[entry.key] = entry.value;
        continue;
      }
      try {
        if (File(entry.value.path).existsSync()) {
          await File(entry.value.path).delete();
        }
      } catch (_) {}
    }
    state = AudioCacheState(entries: kept);
    await _persist();
    // 顺带清理崩溃遗留的 .tmp 和未登记文件，避免孤儿文件堆积。
    try {
      final directory = await _cacheDirectory();
      final keepPaths = kept.values.map((entry) => entry.path).toSet();
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File || keepPaths.contains(entity.path)) continue;
        await entity.delete();
      }
    } catch (_) {}
  }

  String _audioCacheFileName(Track track, BiliPlaybackSource source) {
    final title = _sanitizeCacheFileName(track.title).trim();
    final artist = _sanitizeCacheFileName(track.artist).trim();
    final prefix = artist.isEmpty ? title : '$artist - $title';
    final safePrefix = prefix.isEmpty ? track.id : prefix;
    final suffix = track.id.length <= 8
        ? _sanitizeCacheFileName(track.id)
        : _sanitizeCacheFileName(track.id.substring(track.id.length - 8));
    return '${safePrefix.substring(0, min(safePrefix.length, 96))}-$suffix.${_cacheExtension(source)}';
  }
}

String _sanitizeCacheFileName(String value) =>
    value.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');

String _cacheExtension(BiliPlaybackSource source) {
  final codecs = source.codecs?.toLowerCase() ?? '';
  final mimeType = source.mimeType?.toLowerCase() ?? '';
  if (source.isLossless || codecs.contains('flac')) return 'flac';
  if (mimeType.contains('mp4') || codecs.contains('mp4a')) return 'm4a';
  return 'm4s';
}

final audioCacheProvider =
    NotifierProvider<AudioCacheNotifier, AudioCacheState>(
      AudioCacheNotifier.new,
    );
