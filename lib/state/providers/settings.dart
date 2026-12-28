part of '../providers.dart';

ThemeMode decodeThemeMode(String? value) {
  return switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

String encodeThemeMode(ThemeMode mode) {
  return switch (mode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    ThemeMode.system => 'system',
  };
}

extension ThemeModeLabelX on ThemeMode {
  String get label => switch (this) {
    ThemeMode.system => '跟随系统',
    ThemeMode.light => '浅色',
    ThemeMode.dark => '深色',
  };
}

final themeModeBootstrapProvider = Provider<ThemeMode?>((ref) => null);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  bool _hydrated = false;

  @override
  ThemeMode build() {
    final bootstrap = ref.read(themeModeBootstrapProvider);
    if (!_hydrated) {
      _hydrated = true;
      if (bootstrap == null) unawaited(_load());
    }
    return bootstrap ?? ThemeMode.system;
  }

  Future<void> _load() async {
    final value = await ref.read(appLocalStoreProvider).readThemeMode();
    if (value != null) state = decodeThemeMode(value);
  }

  /// 顶栏快捷切换：跟随系统 → 浅色 → 深色 → 跟随系统。
  void cycle() {
    final order = ThemeMode.values;
    set(order[(state.index + 1) % order.length]);
  }

  void set(ThemeMode mode) {
    state = mode;
    unawaited(
      ref.read(appLocalStoreProvider).saveThemeMode(encodeThemeMode(mode)),
    );
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

ThemeAccent decodeThemeAccent(String? value) {
  for (final accent in ThemeAccent.values) {
    if (accent.name == value) return accent;
  }
  return ThemeAccent.bilibili;
}

String encodeThemeAccent(ThemeAccent accent) => accent.name;

final themeAccentBootstrapProvider = Provider<ThemeAccent?>((ref) => null);

class ThemeAccentNotifier extends Notifier<ThemeAccent> {
  bool _hydrated = false;

  @override
  ThemeAccent build() {
    final bootstrap = ref.read(themeAccentBootstrapProvider);
    if (!_hydrated) {
      _hydrated = true;
      if (bootstrap == null) unawaited(_load());
    }
    return bootstrap ?? ThemeAccent.bilibili;
  }

  Future<void> _load() async {
    final value = await ref.read(appLocalStoreProvider).readThemeAccent();
    if (value != null) state = decodeThemeAccent(value);
  }

  void set(ThemeAccent accent) {
    state = accent;
    unawaited(
      ref
          .read(appLocalStoreProvider)
          .saveThemeAccent(encodeThemeAccent(accent)),
    );
  }
}

final themeAccentProvider = NotifierProvider<ThemeAccentNotifier, ThemeAccent>(
  ThemeAccentNotifier.new,
);

class WindowCloseBehaviorNotifier extends Notifier<WindowCloseBehavior> {
  bool _hydrated = false;

  @override
  WindowCloseBehavior build() {
    if (!_hydrated) {
      _hydrated = true;
      unawaited(_load());
    }
    return WindowCloseBehavior.tray;
  }

  Future<void> _load() async {
    final value = await ref
        .read(appLocalStoreProvider)
        .readWindowCloseBehavior();
    if (value == null) return;
    state = _decode(value);
  }

  void set(WindowCloseBehavior behavior) {
    state = behavior;
    unawaited(
      ref.read(appLocalStoreProvider).saveWindowCloseBehavior(behavior.value),
    );
  }

  WindowCloseBehavior _decode(String value) {
    return switch (value) {
      'minimize' => WindowCloseBehavior.minimize,
      'exit' => WindowCloseBehavior.exit,
      _ => WindowCloseBehavior.tray,
    };
  }
}

final windowCloseBehaviorProvider =
    NotifierProvider<WindowCloseBehaviorNotifier, WindowCloseBehavior>(
      WindowCloseBehaviorNotifier.new,
    );

@immutable
class PlaybackSettings {
  const PlaybackSettings({
    this.audioQuality = AudioQualityPreference.auto,
    this.playbackSpeed = 1.0,
    this.lyricsSourcePreference = LyricsSourcePreference.auto,
    this.immersiveDefaultTheme = ImmersiveThemePreference.standard,
    this.immersiveFullscreen = false,
    this.volumeLevelingEnabled = false,
    this.equalizerEnabled = false,
    this.equalizerPreset = EqualizerPreset.flat,
    this.equalizerGains = const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.historyLimit = 100,
    this.lowPerformanceMode = false,
  });

  final AudioQualityPreference audioQuality;
  final double playbackSpeed;
  final LyricsSourcePreference lyricsSourcePreference;
  final ImmersiveThemePreference immersiveDefaultTheme;
  final bool immersiveFullscreen;
  final bool volumeLevelingEnabled;
  final bool equalizerEnabled;
  final EqualizerPreset equalizerPreset;
  final List<double> equalizerGains;
  final int historyLimit;

  /// 低性能模式：跳过启动动画、简化沉浸页、降低播放器缓冲与刷新频率，
  /// 面向 2GB 内存 / 低端 CPU 设备（如 Shanling M3X）。
  final bool lowPerformanceMode;

  PlaybackSettings copyWith({
    AudioQualityPreference? audioQuality,
    double? playbackSpeed,
    LyricsSourcePreference? lyricsSourcePreference,
    ImmersiveThemePreference? immersiveDefaultTheme,
    bool? immersiveFullscreen,
    bool? volumeLevelingEnabled,
    bool? equalizerEnabled,
    EqualizerPreset? equalizerPreset,
    List<double>? equalizerGains,
    int? historyLimit,
    bool? lowPerformanceMode,
  }) {
    return PlaybackSettings(
      audioQuality: audioQuality ?? this.audioQuality,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      lyricsSourcePreference:
          lyricsSourcePreference ?? this.lyricsSourcePreference,
      immersiveDefaultTheme:
          immersiveDefaultTheme ?? this.immersiveDefaultTheme,
      immersiveFullscreen: immersiveFullscreen ?? this.immersiveFullscreen,
      volumeLevelingEnabled:
          volumeLevelingEnabled ?? this.volumeLevelingEnabled,
      equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
      equalizerPreset: equalizerPreset ?? this.equalizerPreset,
      equalizerGains: equalizerGains == null
          ? this.equalizerGains
          : List<double>.from(equalizerGains),
      historyLimit: historyLimit ?? this.historyLimit,
      lowPerformanceMode: lowPerformanceMode ?? this.lowPerformanceMode,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'audioQuality': audioQuality.name,
      'playbackSpeed': playbackSpeed,
      'lyricsSourcePreference': lyricsSourcePreference.name,
      'immersiveDefaultTheme': immersiveDefaultTheme.name,
      'immersiveFullscreen': immersiveFullscreen,
      'volumeLevelingEnabled': volumeLevelingEnabled,
      'equalizerEnabled': equalizerEnabled,
      'equalizerPreset': equalizerPreset.name,
      'equalizerGains': equalizerGains,
      'historyLimit': historyLimit,
      'lowPerformanceMode': lowPerformanceMode,
    };
  }

  factory PlaybackSettings.fromJson(
    Map<String, dynamic> json, {
    bool lowPerformanceDefault = false,
  }) {
    return PlaybackSettings(
      audioQuality: _enumFromName(
        AudioQualityPreference.values,
        json['audioQuality'],
        AudioQualityPreference.auto,
      ),
      playbackSpeed: _clampPlaybackSpeed(json['playbackSpeed']),
      lyricsSourcePreference: _enumFromName(
        LyricsSourcePreference.values,
        json['lyricsSourcePreference'],
        LyricsSourcePreference.auto,
      ),
      immersiveDefaultTheme: _enumFromName(
        ImmersiveThemePreference.values,
        json['immersiveDefaultTheme'],
        ImmersiveThemePreference.standard,
      ),
      immersiveFullscreen: json['immersiveFullscreen'] == true,
      volumeLevelingEnabled: json['volumeLevelingEnabled'] == true,
      equalizerEnabled: json['equalizerEnabled'] == true,
      equalizerPreset: _enumFromName(
        EqualizerPreset.values,
        json['equalizerPreset'],
        EqualizerPreset.flat,
      ),
      equalizerGains: normalizeEqualizerGains(json['equalizerGains']),
      historyLimit: _clampHistoryLimit(json['historyLimit']),
      lowPerformanceMode: json.containsKey('lowPerformanceMode')
          ? json['lowPerformanceMode'] == true
          : lowPerformanceDefault,
    );
  }
}

enum ImmersiveThemePreference {
  standard('普通'),
  vinyl('黑胶'),
  tilt('倾诉'),
  fume('浮名'),
  partita('云阶');

  const ImmersiveThemePreference(this.label);

  final String label;

  String get description => '打开沉浸模式时默认进入$label主题';
}

T _enumFromName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  final name = raw?.toString();
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

double _clampPlaybackSpeed(Object? raw) {
  final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
  return (value ?? 1.0).clamp(0.5, 2.0).toDouble();
}

int _clampHistoryLimit(Object? raw) {
  final value = raw is num ? raw.toInt() : int.tryParse('$raw');
  return (value ?? 100).clamp(20, 500).toInt();
}

String _pathJoin(String left, String right) {
  final separator = Platform.pathSeparator;
  return left.endsWith(separator) ? '$left$right' : '$left$separator$right';
}

Future<Directory> _managedCacheDirectory() async {
  Directory base;
  try {
    base = await getApplicationCacheDirectory().timeout(
      const Duration(seconds: 3),
    );
  } catch (_) {
    base = await getTemporaryDirectory().timeout(const Duration(seconds: 3));
  }
  final directory = Directory(_pathJoin(base.path, 'BiliTune'));
  if (!await directory.exists()) {
    await directory.create(recursive: true);
  }
  return directory;
}

Future<int> _directorySizeBytes(Directory directory) async {
  if (!await directory.exists()) return 0;
  var total = 0;
  final deadline = DateTime.now().add(const Duration(seconds: 12));
  final pending = <Directory>[directory];

  while (pending.isNotEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Cache size scan timed out.');
    }

    final current = pending.removeLast();
    await for (final entity
        in current
            .list(followLinks: false)
            .timeout(const Duration(seconds: 3))) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Cache size scan timed out.');
      }
      try {
        if (entity is File) {
          total += await entity.length().timeout(
            const Duration(milliseconds: 500),
          );
        } else if (entity is Directory) {
          pending.add(entity);
        }
      } catch (_) {}
    }
  }

  return total;
}

Future<void> _deleteDirectoryContents(
  Directory directory, {
  Set<String> keepTopLevelDirs = const <String>{},
}) async {
  if (!await directory.exists()) return;
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  final entries = <FileSystemEntity>[];
  final pending = <Directory>[directory];

  while (pending.isNotEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Cache clear timed out.');
    }

    final current = pending.removeLast();
    final isRoot = current.path == directory.path;
    await for (final entity
        in current
            .list(followLinks: false)
            .timeout(const Duration(seconds: 3))) {
      if (isRoot &&
          entity is Directory &&
          keepTopLevelDirs.contains(
            entity.path.split(Platform.pathSeparator).last,
          )) {
        continue;
      }
      entries.add(entity);
      if (entity is Directory) pending.add(entity);
    }
  }

  entries.sort((a, b) => b.path.length.compareTo(a.path.length));
  for (final entity in entries) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Cache clear timed out.');
    }
    try {
      await entity.delete(recursive: true);
    } catch (_) {}
  }
}

final playbackSettingsBootstrapProvider = Provider<PlaybackSettings?>(
  (ref) => null,
);

class PlaybackSettingsNotifier extends Notifier<PlaybackSettings> {
  bool _hydrated = false;

  @override
  PlaybackSettings build() {
    if (!_hydrated) {
      _hydrated = true;
      unawaited(_load());
    }
    return ref.read(playbackSettingsBootstrapProvider) ??
        const PlaybackSettings();
  }

  Future<void> _load() async {
    try {
      final raw = await ref.read(appLocalStoreProvider).readPlaybackSettings();
      if (raw != null) {
        // 旧版本保存的设置 JSON 没有 lowPerformanceMode 字段，此时沿用
        // bootstrap 按设备能力算出的默认值，不能被 fromJson 的 false 覆盖。
        state = PlaybackSettings.fromJson(
          raw,
          lowPerformanceDefault: state.lowPerformanceMode,
        );
      }
    } catch (_) {}
  }

  Future<void> setAudioQuality(AudioQualityPreference value) =>
      _update(state.copyWith(audioQuality: value));

  Future<void> setPlaybackSpeed(double value) =>
      _update(state.copyWith(playbackSpeed: _clampPlaybackSpeed(value)));

  Future<void> setLyricsSourcePreference(LyricsSourcePreference value) =>
      _update(state.copyWith(lyricsSourcePreference: value));

  Future<void> setImmersiveDefaultTheme(ImmersiveThemePreference value) =>
      _update(state.copyWith(immersiveDefaultTheme: value));

  Future<void> setImmersiveFullscreen(bool value) =>
      _update(state.copyWith(immersiveFullscreen: value));

  Future<void> setVolumeLevelingEnabled(bool value) =>
      _update(state.copyWith(volumeLevelingEnabled: value));

  Future<void> setEqualizerEnabled(bool value) =>
      _update(state.copyWith(equalizerEnabled: value));

  Future<void> setEqualizerPreset(EqualizerPreset value) => _update(
    state.copyWith(
      equalizerPreset: value,
      equalizerGains: equalizerPresetGains(value),
    ),
  );

  Future<void> setEqualizerBand(int index, double value) async {
    if (index < 0 || index >= equalizerFrequencies.length) return;
    final gains = List<double>.from(state.equalizerGains);
    gains[index] = clampEqualizerGain(value);
    await _update(
      state.copyWith(equalizerPreset: EqualizerPreset.custom, equalizerGains: gains),
    );
  }

  Future<void> setHistoryLimit(int value) async {
    final limit = _clampHistoryLimit(value);
    await _update(state.copyWith(historyLimit: limit));
    final local = ref.read(appLocalStoreProvider);
    final history = await local.readPlaybackHistory();
    final trimmed = history.take(limit).toList(growable: false);
    if (trimmed.length != history.length) {
      await local.savePlaybackHistory(trimmed);
    }
  }

  Future<void> setLowPerformanceMode(bool value) async {
    if (state.lowPerformanceMode == value) return;
    await _update(state.copyWith(lowPerformanceMode: value));
    applyImageCachePolicy(value);
  }

  Future<void> _update(PlaybackSettings next) async {
    state = next;
    await ref.read(appLocalStoreProvider).savePlaybackSettings(next.toJson());
  }
}

final playbackSettingsProvider =
    NotifierProvider<PlaybackSettingsNotifier, PlaybackSettings>(
      PlaybackSettingsNotifier.new,
    );

/// 低性能模式开关的只读镜像，供各页面/播放器组件 watch。
final lowPerformanceModeProvider = Provider<bool>(
  (ref) => ref.watch(
    playbackSettingsProvider.select((state) => state.lowPerformanceMode),
  ),
);

@immutable
class DownloadSettings {
  const DownloadSettings({
    this.directoryPath,
    this.maxConcurrent = 3,
    this.outputFileType = 'audio',
  });

  final String? directoryPath;
  final int maxConcurrent;
  final String outputFileType;

  String get formatLabel => switch (outputFileType) {
    'audio' => '原始音频',
    _ => outputFileType,
  };

  DownloadSettings copyWith({
    Object? directoryPath = _unset,
    int? maxConcurrent,
    String? outputFileType,
  }) {
    return DownloadSettings(
      directoryPath: identical(directoryPath, _unset)
          ? this.directoryPath
          : directoryPath as String?,
      maxConcurrent: maxConcurrent ?? this.maxConcurrent,
      outputFileType: outputFileType ?? this.outputFileType,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'directoryPath': directoryPath,
      'maxConcurrent': maxConcurrent,
      'outputFileType': outputFileType,
    };
  }

  factory DownloadSettings.fromJson(Map<String, dynamic> json) {
    final rawPath = json['directoryPath']?.toString();
    return DownloadSettings(
      directoryPath: rawPath == null || rawPath.trim().isEmpty
          ? null
          : rawPath.trim(),
      maxConcurrent: _clampConcurrentDownloads(json['maxConcurrent']),
      outputFileType: json['outputFileType']?.toString() == 'audio'
          ? 'audio'
          : 'audio',
    );
  }
}

int _clampConcurrentDownloads(Object? raw) {
  final value = raw is num ? raw.toInt() : int.tryParse('$raw');
  return (value ?? 3).clamp(1, 5).toInt();
}

final downloadSettingsBootstrapProvider = Provider<DownloadSettings?>(
  (ref) => null,
);

class DownloadSettingsNotifier extends Notifier<DownloadSettings> {
  bool _hydrated = false;

  @override
  DownloadSettings build() {
    if (!_hydrated) {
      _hydrated = true;
      unawaited(_load());
    }
    return ref.read(downloadSettingsBootstrapProvider) ??
        const DownloadSettings();
  }

  Future<void> _load() async {
    try {
      final raw = await ref.read(appLocalStoreProvider).readDownloadSettings();
      if (raw != null) state = DownloadSettings.fromJson(raw);
    } catch (_) {}
  }

  Future<void> setDirectoryPath(String? path) async {
    final normalized = path?.trim();
    await _update(
      state.copyWith(
        directoryPath: normalized == null || normalized.isEmpty
            ? null
            : normalized,
      ),
    );
  }

  Future<void> setMaxConcurrent(int value) =>
      _update(state.copyWith(maxConcurrent: _clampConcurrentDownloads(value)));

  Future<void> setOutputFileType(String value) => _update(
    state.copyWith(outputFileType: value == 'audio' ? 'audio' : 'audio'),
  );

  Future<void> _update(DownloadSettings next) async {
    state = next;
    await ref.read(appLocalStoreProvider).saveDownloadSettings(next.toJson());
  }
}

final downloadSettingsProvider =
    NotifierProvider<DownloadSettingsNotifier, DownloadSettings>(
      DownloadSettingsNotifier.new,
    );

Future<Directory> _defaultDownloadDirectory() async {
  if (Platform.isAndroid) {
    final base =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final directory = Directory(_pathJoin(base.path, 'BiliTune'));
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  final base =
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final directory = Directory(_pathJoin(base.path, 'BiliTune'));
  if (!await directory.exists()) await directory.create(recursive: true);
  return directory;
}

final downloadDirectoryProvider = FutureProvider<String>((ref) async {
  final settings = ref.watch(downloadSettingsProvider);
  final customPath = settings.directoryPath;
  if (customPath != null && customPath.trim().isNotEmpty) {
    return customPath;
  }
  return (await _defaultDownloadDirectory()).path;
});

@immutable
class CacheState {
  const CacheState({
    this.sizeBytes = 0,
    this.isLoading = false,
    this.errorMessage,
  });

  final int sizeBytes;
  final bool isLoading;
  final String? errorMessage;

  String get label => isLoading
      ? '统计中...'
      : errorMessage != null
      ? '读取失败'
      : Format.bytes(sizeBytes);

  CacheState copyWith({
    int? sizeBytes,
    bool? isLoading,
    Object? errorMessage = _unset,
  }) {
    return CacheState(
      sizeBytes: sizeBytes ?? this.sizeBytes,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class CacheNotifier extends Notifier<CacheState> {
  bool _bootstrapped = false;
  Future<void>? _activeRefresh;

  @override
  CacheState build() {
    if (!_bootstrapped) {
      _bootstrapped = true;
      unawaited(Future<void>.microtask(refresh));
    }
    return const CacheState(isLoading: true);
  }

  Future<void> refresh() async {
    final activeRefresh = _activeRefresh;
    if (activeRefresh != null) return activeRefresh;

    final refresh = _refresh();
    _activeRefresh = refresh;
    try {
      await refresh;
    } finally {
      if (identical(_activeRefresh, refresh)) {
        _activeRefresh = null;
      }
    }
  }

  Future<void> _refresh() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final directory = await _managedCacheDirectory();
      final sizeBytes = await _directorySizeBytes(directory);
      state = CacheState(sizeBytes: sizeBytes, isLoading: false);
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  Future<void> clear() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      // 只清 30 天临时音频缓存，保留歌单长期缓存。
      await ref.read(audioCacheProvider.notifier).clearTemporary();
      final directory = await _managedCacheDirectory();
      await _deleteDirectoryContents(
        directory,
        keepTopLevelDirs: const <String>{_audioCacheDirName},
      );
      await ref.read(appLocalStoreProvider).clearMediaCaches();
      await refresh();
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }
}

final cacheProvider = NotifierProvider<CacheNotifier, CacheState>(
  CacheNotifier.new,
);
