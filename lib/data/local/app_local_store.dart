import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

class AppLocalStore {
  AppLocalStore(this._prefs);

  static const _themeModeKey = 'settings.theme_mode';
  static const _themeAccentKey = 'settings.theme_accent';
  static const _windowCloseBehaviorKey = 'settings.window_close_behavior';
  static const _playbackSettingsKey = 'settings.playback';
  static const _downloadSettingsKey = 'settings.download';
  static const _playbackStateKey = 'playback.state';
  static const _playbackResumeKey = 'playback.resume';
  static const _playbackHistoryKey = 'playback.history';
  static const _searchHistoryKey = 'search.history';
  static const _downloadTasksKey = 'downloads.tasks';
  static const _windowsHotkeysKey = 'settings.windows_hotkeys';
  static const _hiddenFolderIdsKey = 'library.hidden_folder_ids';
  static const _lyricsCacheKey = 'cache.lyrics.v1';
  static const _folderTracksCacheKey = 'cache.folder_tracks.v1';
  static const _audioCacheKey = 'cache.audio.v1';
  static const _mirrorConfigKey = 'cache.mirror_config.v1';
  static const _lyricsCacheMaxEntries = 48;
  static const _folderTracksCacheMaxEntries = 6;

  final SharedPreferencesAsync _prefs;

  Future<String?> readThemeMode() => _prefs.getString(_themeModeKey);

  Future<void> saveThemeMode(String value) =>
      _prefs.setString(_themeModeKey, value);

  Future<String?> readThemeAccent() => _prefs.getString(_themeAccentKey);

  Future<void> saveThemeAccent(String value) =>
      _prefs.setString(_themeAccentKey, value);

  /// 镜像配置缓存：网络不通时仍能用上次拉到的源列表。
  Future<String?> readMirrorConfig() => _prefs.getString(_mirrorConfigKey);

  Future<void> saveMirrorConfig(String value) =>
      _prefs.setString(_mirrorConfigKey, value);

  Future<String?> readWindowCloseBehavior() =>
      _prefs.getString(_windowCloseBehaviorKey);

  Future<void> saveWindowCloseBehavior(String value) =>
      _prefs.setString(_windowCloseBehaviorKey, value);

  Future<Map<String, dynamic>?> readPlaybackSettings() async {
    final raw = await _prefs.getString(_playbackSettingsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      await _prefs.remove(_playbackSettingsKey);
    }
    return null;
  }

  Future<void> savePlaybackSettings(Map<String, dynamic> value) =>
      _prefs.setString(_playbackSettingsKey, jsonEncode(value));

  Future<Map<String, dynamic>?> readDownloadSettings() async {
    final raw = await _prefs.getString(_downloadSettingsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      await _prefs.remove(_downloadSettingsKey);
    }
    return null;
  }

  Future<void> saveDownloadSettings(Map<String, dynamic> value) =>
      _prefs.setString(_downloadSettingsKey, jsonEncode(value));

  Future<Map<String, dynamic>?> readPlaybackState() async {
    final raw = await _prefs.getString(_playbackStateKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      await _prefs.remove(_playbackStateKey);
    }
    return null;
  }

  Future<void> savePlaybackState(Map<String, dynamic> value) =>
      _prefs.setString(_playbackStateKey, jsonEncode(value));

  /// 断点播放锚点：只记录上次那一首的曲目 ID 与恢复位置。
  Future<Map<String, dynamic>?> readPlaybackResume() async {
    final raw = await _prefs.getString(_playbackResumeKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      await _prefs.remove(_playbackResumeKey);
    }
    return null;
  }

  Future<void> savePlaybackResume(Map<String, dynamic> value) =>
      _prefs.setString(_playbackResumeKey, jsonEncode(value));

  Future<void> clearPlaybackResume() => _prefs.remove(_playbackResumeKey);

  Future<List<Track>> readPlaybackHistory() async {
    final raw = await _prefs.getString(_playbackHistoryKey);
    if (raw == null || raw.isEmpty) return const <Track>[];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((item) => Track.fromJson(Map<String, dynamic>.from(item)))
          .where((track) => track.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      await _prefs.remove(_playbackHistoryKey);
      return const <Track>[];
    }
  }

  Future<void> savePlaybackHistory(List<Track> history) => _prefs.setString(
    _playbackHistoryKey,
    jsonEncode(history.map((track) => track.toJson()).toList(growable: false)),
  );

  Future<List<String>> readSearchHistory() async {
    final raw = await _prefs.getString(_searchHistoryKey);
    if (raw == null || raw.isEmpty) return const <String>[];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((item) => item.toString()).toList(growable: false);
    } catch (_) {
      await _prefs.remove(_searchHistoryKey);
      return const <String>[];
    }
  }

  Future<void> saveSearchHistory(List<String> history) =>
      _prefs.setString(_searchHistoryKey, jsonEncode(history));

  Future<List<DownloadTask>> readDownloadTasks() async {
    final raw = await _prefs.getString(_downloadTasksKey);
    if (raw == null || raw.isEmpty) return const <DownloadTask>[];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((item) => DownloadTask.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } catch (_) {
      await _prefs.remove(_downloadTasksKey);
      return const <DownloadTask>[];
    }
  }

  Future<void> saveDownloadTasks(List<DownloadTask> tasks) => _prefs.setString(
    _downloadTasksKey,
    jsonEncode(tasks.map((task) => task.toJson()).toList(growable: false)),
  );

  Future<List<Map<String, dynamic>>> readWindowsHotkeys() async {
    final raw = await _prefs.getString(_windowsHotkeysKey);
    if (raw == null || raw.isEmpty) return const <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(growable: false);
      }
    } catch (_) {
      await _prefs.remove(_windowsHotkeysKey);
    }
    return const <Map<String, dynamic>>[];
  }

  Future<void> saveWindowsHotkeys(List<Map<String, dynamic>> bindings) =>
      _prefs.setString(_windowsHotkeysKey, jsonEncode(bindings));

  Future<List<int>> readHiddenFolderIds() async {
    final raw = await _prefs.getString(_hiddenFolderIdsKey);
    if (raw == null || raw.isEmpty) return const <int>[];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((item) {
            if (item is num) return item.toInt();
            return int.tryParse(item.toString());
          })
          .whereType<int>()
          .toList(growable: false);
    } catch (_) {
      await _prefs.remove(_hiddenFolderIdsKey);
      return const <int>[];
    }
  }

  Future<void> saveHiddenFolderIds(List<int> folderIds) =>
      _prefs.setString(_hiddenFolderIdsKey, jsonEncode(folderIds));

  Future<Map<String, dynamic>> _readJsonMap(String key) async {
    final raw = await _prefs.getString(key);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  int _savedAtMs(Object? entry) {
    if (entry is Map) {
      final value = entry['savedAt'];
      if (value is num) return value.toInt();
    }
    return 0;
  }

  void _trimCacheMap(
    Map<String, dynamic> map,
    int maxEntries,
  ) {
    if (map.length <= maxEntries) return;
    final keys = map.keys.toList(growable: false)
      ..sort((a, b) => _savedAtMs(map[a]).compareTo(_savedAtMs(map[b])));
    for (final key in keys.take(map.length - maxEntries)) {
      map.remove(key);
    }
  }

  /// 读取歌词缓存。key 由调用方组合（如 `来源:曲目ID`），过期返回 null。
  Future<List<LyricLine>?> readLyricsCache(String key) async {
    try {
      final map = await _readJsonMap(_lyricsCacheKey);
      final entry = map[key];
      if (entry is! Map) return null;
      final expiresAt = (entry['expiresAt'] as num?)?.toInt();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (expiresAt == null || now > expiresAt) return null;
      final rawLines = entry['lines'];
      if (rawLines is! List) return null;
      final lines = <LyricLine>[];
      for (final item in rawLines) {
        if (item is List && item.length >= 2) {
          lines.add(
            LyricLine(
              time: Duration(milliseconds: (item[0] as num?)?.toInt() ?? 0),
              text: item[1]?.toString() ?? '',
            ),
          );
        }
      }
      return lines;
    } catch (_) {
      return null;
    }
  }

  /// 写入歌词缓存；空结果只保留 7 天，正常歌词保留 30 天，最多 48 首。
  Future<void> saveLyricsCache(String key, List<LyricLine> lines) async {
    try {
      final map = await _readJsonMap(_lyricsCacheKey);
      final now = DateTime.now().millisecondsSinceEpoch;
      final ttl = lines.isEmpty
          ? const Duration(days: 7)
          : const Duration(days: 30);
      map[key] = <String, dynamic>{
        'expiresAt': now + ttl.inMilliseconds,
        'savedAt': now,
        'lines': [
          for (final line in lines) <Object>[line.time.inMilliseconds, line.text],
        ],
      };
      _trimCacheMap(map, _lyricsCacheMaxEntries);
      await _prefs.setString(_lyricsCacheKey, jsonEncode(map));
    } catch (_) {}
  }

  /// 读取收藏夹歌曲缓存；过期返回 null。最多缓存最近使用的 6 个歌单。
  Future<List<Track>?> readFolderTracksCache(int mediaId) async {
    try {
      final map = await _readJsonMap(_folderTracksCacheKey);
      final entry = map['$mediaId'];
      if (entry is! Map) return null;
      final expiresAt = (entry['expiresAt'] as num?)?.toInt();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (expiresAt == null || now > expiresAt) return null;
      final rawTracks = entry['tracks'];
      if (rawTracks is! List) return null;
      final tracks = <Track>[];
      for (final item in rawTracks) {
        if (item is Map) {
          final track = Track.fromJson(Map<String, dynamic>.from(item));
          if (track.id.isNotEmpty) tracks.add(track);
        }
      }
      return tracks;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveFolderTracksCache(
    int mediaId,
    List<Track> tracks,
  ) async {
    try {
      final map = await _readJsonMap(_folderTracksCacheKey);
      final now = DateTime.now().millisecondsSinceEpoch;
      map['$mediaId'] = <String, dynamic>{
        'expiresAt': now + const Duration(days: 14).inMilliseconds,
        'savedAt': now,
        'tracks': [
          for (final track in tracks) track.toJson(),
        ],
      };
      _trimCacheMap(map, _folderTracksCacheMaxEntries);
      await _prefs.setString(_folderTracksCacheKey, jsonEncode(map));
    } catch (_) {}
  }

  /// 音频文件缓存索引：key 为 downloadTrackKey，value 为 AudioCacheEntry JSON。
  Future<Map<String, dynamic>> readAudioCache() async {
    final map = await _readJsonMap(_audioCacheKey);
    return map.map((key, value) => MapEntry(key, value));
  }

  Future<void> saveAudioCache(Map<String, dynamic> entries) =>
      _prefs.setString(_audioCacheKey, jsonEncode(entries));

  Future<void> clearMediaCaches() async {
    try {
      await _prefs.remove(_lyricsCacheKey);
      await _prefs.remove(_folderTracksCacheKey);
    } catch (_) {}
  }
}
