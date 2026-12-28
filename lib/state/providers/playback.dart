part of '../providers.dart';

enum PlayRepeatMode { off, all, one }

enum PlayMode { sequence, loopAll, loopOne, shuffle }

extension PlayModeX on PlayMode {
  String get label => switch (this) {
    PlayMode.sequence => '顺序播放',
    PlayMode.loopAll => '列表循环',
    PlayMode.loopOne => '单曲循环',
    PlayMode.shuffle => '随机播放',
  };
}

({bool shuffle, PlayRepeatMode repeat}) playbackFlagsForMode(PlayMode mode) {
  return switch (mode) {
    PlayMode.sequence => (shuffle: false, repeat: PlayRepeatMode.off),
    PlayMode.loopAll => (shuffle: false, repeat: PlayRepeatMode.all),
    PlayMode.loopOne => (shuffle: false, repeat: PlayRepeatMode.one),
    PlayMode.shuffle => (shuffle: true, repeat: PlayRepeatMode.all),
  };
}

@immutable
class PlaybackState {
  const PlaybackState({
    this.track,
    this.queue = const <Track>[],
    this.source,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.bufferAhead = Duration.zero,
    this.isBuffering = false,
    this.bufferingPercentage = 0,
    this.mediaDuration,
    this.shuffle = false,
    this.repeat = PlayRepeatMode.off,
    this.volume = 0.7,
    this.liked = false,
    this.errorMessage,
  });

  final Track? track;
  final List<Track> queue;
  final BiliPlaybackSource? source;
  final bool isPlaying;
  final Duration position;
  final Duration bufferAhead;
  final bool isBuffering;
  final double bufferingPercentage;
  final Duration? mediaDuration;
  final bool shuffle;
  final PlayRepeatMode repeat;
  final double volume;
  final bool liked;
  final String? errorMessage;

  Duration get duration => mediaDuration ?? track?.duration ?? Duration.zero;

  PlayMode get playMode {
    if (shuffle) return PlayMode.shuffle;
    return switch (repeat) {
      PlayRepeatMode.off => PlayMode.sequence,
      PlayRepeatMode.all => PlayMode.loopAll,
      PlayRepeatMode.one => PlayMode.loopOne,
    };
  }

  double get progress {
    final total = duration.inMilliseconds;
    if (total == 0) return 0;
    return (position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  double get bufferProgress {
    final total = duration.inMilliseconds;
    if (total == 0) return 0;
    final buffered = position + bufferAhead;
    return (buffered.inMilliseconds / total).clamp(0.0, 1.0);
  }

  Duration get bufferedPosition => position + bufferAhead;

  PlaybackState copyWith({
    Object? track = _unset,
    List<Track>? queue,
    Object? source = _unset,
    bool? isPlaying,
    Duration? position,
    Duration? bufferAhead,
    bool? isBuffering,
    double? bufferingPercentage,
    Object? mediaDuration = _unset,
    bool? shuffle,
    PlayRepeatMode? repeat,
    double? volume,
    bool? liked,
    Object? errorMessage = _unset,
  }) {
    return PlaybackState(
      track: identical(track, _unset) ? this.track : track as Track?,
      queue: queue ?? this.queue,
      source: identical(source, _unset)
          ? this.source
          : source as BiliPlaybackSource?,
      isPlaying: isPlaying ?? this.isPlaying,
      position: position ?? this.position,
      bufferAhead: bufferAhead ?? this.bufferAhead,
      isBuffering: isBuffering ?? this.isBuffering,
      bufferingPercentage: bufferingPercentage ?? this.bufferingPercentage,
      mediaDuration: identical(mediaDuration, _unset)
          ? this.mediaDuration
          : mediaDuration as Duration?,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      volume: volume ?? this.volume,
      liked: liked ?? this.liked,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'track': track?.toJson(),
      'queue': queue.map((track) => track.toJson()).toList(growable: false),
      'source': source?.toJson(),
      'isPlaying': isPlaying,
      'positionMs': position.inMilliseconds,
      'bufferAheadMs': bufferAhead.inMilliseconds,
      'isBuffering': isBuffering,
      'bufferingPercentage': bufferingPercentage,
      'mediaDurationMs': mediaDuration?.inMilliseconds,
      'shuffle': shuffle,
      'repeat': repeat.name,
      'volume': volume,
      'liked': liked,
      'errorMessage': errorMessage,
    };
  }

  factory PlaybackState.fromJson(Map<String, dynamic> json) {
    final track = json['track'] is Map
        ? Track.fromJson(Map<String, dynamic>.from(json['track'] as Map))
        : null;
    final queue =
        (json['queue'] as List?)
            ?.whereType<Map>()
            .map((item) => Track.fromJson(Map<String, dynamic>.from(item)))
            .where((track) => track.id.isNotEmpty)
            .toList(growable: false) ??
        const <Track>[];
    final repeatName = json['repeat']?.toString();
    final repeat = PlayRepeatMode.values.firstWhere(
      (mode) => mode.name == repeatName,
      orElse: () => PlayRepeatMode.off,
    );
    final mediaDurationMs = (json['mediaDurationMs'] as num?)?.toInt();
    return PlaybackState(
      track: track,
      queue: queue,
      source: null,
      isPlaying: json['isPlaying'] == true,
      position: Duration(
        milliseconds: (json['positionMs'] as num?)?.toInt() ?? 0,
      ),
      bufferAhead: Duration(
        milliseconds: (json['bufferAheadMs'] as num?)?.toInt() ?? 0,
      ),
      isBuffering: json['isBuffering'] == true,
      bufferingPercentage:
          (json['bufferingPercentage'] as num?)?.toDouble() ?? 0,
      mediaDuration: mediaDurationMs == null
          ? null
          : Duration(milliseconds: mediaDurationMs),
      shuffle: json['shuffle'] == true,
      repeat: repeat,
      volume: ((json['volume'] as num?)?.toDouble() ?? 0.7).clamp(0.0, 1.0),
      liked: json['liked'] == true,
      errorMessage: json['errorMessage']?.toString(),
    );
  }
}

@immutable
class SleepTimerState {
  const SleepTimerState({
    this.isActive = false,
    this.totalMinutes = 0,
    this.remaining = Duration.zero,
  });

  final bool isActive;
  final int totalMinutes;
  final Duration remaining;

  String get remainingLabel {
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    if (minutes >= 1) return '还剩 $minutes 分 ${seconds.toString().padLeft(2, '0')} 秒';
    return '还剩 $seconds 秒';
  }
}

/// 睡眠定时的显示状态。真正计时在 PlaybackNotifier，
/// 这里只做只读镜像，避免每秒刷新 PlaybackState 触发持久化与系统媒体同步。
class SleepTimerNotifier extends Notifier<SleepTimerState> {
  @override
  SleepTimerState build() => const SleepTimerState();

  void update({
    required bool isActive,
    required int totalMinutes,
    required Duration remaining,
  }) {
    state = SleepTimerState(
      isActive: isActive,
      totalMinutes: totalMinutes,
      remaining: remaining,
    );
  }

  void reset() => state = const SleepTimerState();
}

final sleepTimerProvider =
    NotifierProvider<SleepTimerNotifier, SleepTimerState>(
      SleepTimerNotifier.new,
    );

bool _sameEqualizerGains(List<double>? left, List<double>? right) {
  if (left == null || right == null) return left == right;
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if ((left[i] - right[i]).abs() > 0.01) return false;
  }
  return true;
}

bool _shouldBypassAudioFilters(BiliPlaybackSource? source) {
  if (source == null) return false;
  if (source.isLossless) return true;
  final codecs = source.codecs?.toLowerCase() ?? '';
  final mimeType = source.mimeType?.toLowerCase() ?? '';
  const riskyTokens = <String>['flac', 'dolby', 'e-ac-3', 'ec-3', 'ac-3', 'dts'];
  return riskyTokens.any(
    (token) => codecs.contains(token) || mimeType.contains(token),
  );
}

class PlaybackNotifier extends Notifier<PlaybackState> {
  /// 音源解析失败时的退避间隔：首次 + 2 次重试 = 最多 3 次尝试。
  static const _sourceRetryDelays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 3),
  ];

  Timer? _bufferingFallbackTimer;
  Timer? _playbackPersistTimer;
  Timer? _systemMediaSyncTimer;
  Timer? _sleepTimer;
  DateTime? _sleepDeadline;
  Duration _sleepTotal = Duration.zero;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _random = Random();

  /// 洗牌待播袋：一轮内每个曲目 ID 恰好出现一次，播完重洗。
  /// 必须可增长：推进时用 removeAt(0)/remove(id) 消费。
  List<String> _shuffleBag = <String>[];
  /// 生成待播袋时的队列 ID 集合，队列增删后需要重洗。
  Set<String> _shuffleQueueIds = const <String>{};
  /// 上一轮末曲，新一轮首曲要避开它。
  String? _shuffleLastTail;

  /// 播放请求代次。连续切歌时旧请求的异步结果不得覆盖新曲，
  /// 否则 state.track 已更新而 player 仍停在旧流，表现为播放栏和音频脱节。
  int _playGeneration = 0;

  /// 串行化 player.open，避免 mpv 并发 open 后停在先完成的旧流上。
  Future<void> _sourceOpenChain = Future<void>.value();

  mk.Player? _player;
  Future<void>? _playerConfiguration;
  DateTime? _lastPlaybackPersistAt;
  DateTime? _lastSystemMediaSyncAt;
  Duration? _lastPositionEmit;
  bool _handledBootstrap = false;

  /// 断点播放锚点：只记上次那一首的恢复位置，独立于实时 position，
  /// 避免 playTrack 清零进度时把断点一起抹掉。
  PlaybackResume? _resumeAnchor;
  Future<void> _resumeWriteChain = Future<void>.value();

  /// 当前播放队列是否来自用户歌单（决定自动缓存是否长期保留）。
  bool _queueFromPlaylist = false;

  bool get _lowPerformanceMode =>
      ref.read(playbackSettingsProvider).lowPerformanceMode;

  Duration get _effectivePlaybackPersistInterval => _lowPerformanceMode
      ? _lowPerformancePlaybackPersistInterval
      : _playbackPersistInterval;

  Duration get _effectiveSystemMediaSyncInterval => _lowPerformanceMode
      ? _lowPerformanceSystemMediaSyncInterval
      : _systemMediaSyncInterval;

  @override
  PlaybackState build() {
    final initial =
        ref.read(playbackBootstrapProvider) ?? const PlaybackState();
    ref.listen<PlaybackSettings>(playbackSettingsProvider, (previous, next) {
      final audioSettingsChanged =
          previous?.playbackSpeed != next.playbackSpeed ||
          previous?.equalizerEnabled != next.equalizerEnabled ||
          previous?.equalizerPreset != next.equalizerPreset ||
          !_sameEqualizerGains(
            previous?.equalizerGains,
            next.equalizerGains,
          );
      if (audioSettingsChanged) {
        unawaited(_applyPlaybackSettings(next));
      }
      if (previous?.lowPerformanceMode != next.lowPerformanceMode) {
        _lastPositionEmit = null;
        unawaited(_applyMpvPerformanceSettings(next.lowPerformanceMode));
      }
    });
    listenSelf((previous, next) {
      _syncSystemMediaThrottled(previous, next);
      _persistPlaybackStateThrottled(previous, next);
    });
    SystemMediaControls.instance.bind(
      onTogglePlay: togglePlay,
      onNext: () async => next(source: 'media-btn'),
      onPrevious: () async => previous(),
      onSeek: seek,
    );

    ref.onDispose(() {
      _bufferingFallbackTimer?.cancel();
      _playbackPersistTimer?.cancel();
      _systemMediaSyncTimer?.cancel();
      _sleepTimer?.cancel();
      for (final subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
    });

    if (!_handledBootstrap) {
      _handledBootstrap = true;
      _resumeAnchor = ref.read(playbackResumeBootstrapProvider);
      // 断点播放：重启后停在暂停态，等用户点播放时从 _resumeAnchor 续播，
      // 不自动开播，也不让自动播放把磁盘上的断点覆盖成 0。
      final pausedInitial = initial.isPlaying
          ? initial.copyWith(isPlaying: false, isBuffering: false)
          : initial;
      unawaited(
        Future<void>.microtask(() async {
          _syncSystemMediaNow(pausedInitial);
          if (initial.isPlaying) {
            await _persistPlaybackStateNow(pausedInitial);
          }
        }),
      );
      return pausedInitial;
    }
    return state;
  }

  void _persistPlaybackStateThrottled(
    PlaybackState? previous,
    PlaybackState playback,
  ) {
    if (_skipNetworkBootstrap) return;

    if (_shouldPersistPlaybackImmediately(previous, playback)) {
      _playbackPersistTimer?.cancel();
      _playbackPersistTimer = null;
      unawaited(_persistPlaybackStateNow(playback));
      return;
    }

    final now = DateTime.now();
    final last = _lastPlaybackPersistAt;
    final interval = _effectivePlaybackPersistInterval;
    if (last == null || now.difference(last) >= interval) {
      unawaited(_persistPlaybackStateNow(playback));
      return;
    }

    _playbackPersistTimer ??= Timer(
      interval - now.difference(last),
      () {
        _playbackPersistTimer = null;
        unawaited(_persistPlaybackStateNow(state));
      },
    );
  }

  bool _queueChanged(List<Track> previous, List<Track> current) {
    if (identical(previous, current)) return false;
    if (previous.length != current.length) return true;
    return _queueKey(previous) != _queueKey(current);
  }

  bool _shouldPersistPlaybackImmediately(
    PlaybackState? previous,
    PlaybackState playback,
  ) {
    if (previous == null) return true;
    return previous.track?.id != playback.track?.id ||
        previous.source?.url != playback.source?.url ||
        _queueChanged(previous.queue, playback.queue) ||
        previous.isPlaying != playback.isPlaying ||
        previous.shuffle != playback.shuffle ||
        previous.repeat != playback.repeat ||
        previous.volume != playback.volume ||
        previous.liked != playback.liked ||
        previous.errorMessage != playback.errorMessage;
  }

  Future<void> _persistPlaybackStateNow(PlaybackState playback) async {
    if (_skipNetworkBootstrap) return;
    _lastPlaybackPersistAt = DateTime.now();
    try {
      await ref
          .read(appLocalStoreProvider)
          .savePlaybackState(playback.toJson());
    } catch (_) {}
    _captureResumeAnchor(playback);
  }

  Future<void> _writeResumeAnchor(PlaybackResume? anchor) {
    if (_skipNetworkBootstrap) return Future<void>.value();
    final task = _resumeWriteChain.then((_) async {
      try {
        final store = ref.read(appLocalStoreProvider);
        if (anchor == null) {
          await store.clearPlaybackResume();
        } else {
          await store.savePlaybackResume(anchor.toJson());
        }
      } catch (_) {}
    });
    _resumeWriteChain = task;
    return task;
  }

  void _captureResumeAnchor(PlaybackState playback) {
    final track = playback.track;
    final position = playback.position;
    if (track == null || position <= Duration.zero || playback.source == null) {
      return;
    }
    final anchor = PlaybackResume(trackId: track.id, position: position);
    _resumeAnchor = anchor;
    unawaited(_writeResumeAnchor(anchor));
  }

  Future<void> saveNow() {
    _playbackPersistTimer?.cancel();
    _playbackPersistTimer = null;
    return _persistPlaybackStateNow(state);
  }

  mk.Player _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final player = ref.read(mediaPlayerProvider);
    _player = player;

    _subscriptions.addAll([
      player.stream.buffering.listen((buffering) {
        state = state.copyWith(isBuffering: buffering);
        if (buffering) {
          _bufferingFallbackTimer?.cancel();
          final source = state.source;
          if (source != null && source.backupUrls.isNotEmpty) {
            _bufferingFallbackTimer = Timer(
              const Duration(seconds: 8),
              () => _tryBackupSource(),
            );
          }
        } else {
          _bufferingFallbackTimer?.cancel();
          _bufferingFallbackTimer = null;
        }
      }),
      player.stream.buffer.listen((bufferAhead) {
        state = state.copyWith(bufferAhead: bufferAhead);
      }),
      player.stream.bufferingPercentage.listen((bufferingPercentage) {
        state = state.copyWith(bufferingPercentage: bufferingPercentage);
      }),
      player.stream.position.listen((position) {
        if (state.source == null) return;
        if (_lowPerformanceMode) {
          final last = _lastPositionEmit;
          if (last != null &&
              (position - last).abs() <
                  const Duration(milliseconds: 500)) {
            return;
          }
        }
        _lastPositionEmit = position;
        state = state.copyWith(position: position);
      }),
      player.stream.duration.listen((duration) {
        if (duration > Duration.zero) {
          state = state.copyWith(mediaDuration: duration);
        }
      }),
      player.stream.playing.listen((playing) {
        if (state.source != null) {
          if (!playing) _captureResumeAnchor(state);
          state = state.copyWith(isPlaying: playing);
        }
        RuntimeDiagnostics.instance.event(
          'AUDIO',
          'playing=$playing track=${state.track?.id ?? '-'} '
          'src=${state.source?.url.length ?? -1}',
        );
      }),
      player.stream.volume.listen((volume) {
        state = state.copyWith(volume: (volume / 100).clamp(0.0, 1.0));
      }),
      player.stream.error.listen((message) {
        if (message.isEmpty) return;
        _bufferingFallbackTimer?.cancel();
        _bufferingFallbackTimer = null;
        // 解析重试阶段由 playTrack 的 catch 处理，忽略滞后到达的旧错误。
        if (state.source == null) return;
        final current = state.track;
        if (current == null) return;
        debugPrint('BiliTune stream error, fallback to next track: $message');
        state = state.copyWith(isBuffering: false, errorMessage: null);
        _fallbackToNextTrack(<String>{current.id}, message);
      }),
      player.stream.completed.listen((completed) {
        if (!completed) return;
        RuntimeDiagnostics.instance.event(
          'AUDIO',
          'completed track=${state.track?.id ?? '-'}',
        );
        if (state.repeat == PlayRepeatMode.one) {
          unawaited(player.seek(Duration.zero));
          unawaited(player.play());
        } else {
          next(source: 'completed');
        }
      }),
    ]);

    _playerConfiguration ??= _configurePlayer(player);
    unawaited(_playerConfiguration);
    return player;
  }

  Future<void> _configurePlayer(mk.Player player) async {
    final platform = player.platform;
    if (platform is! mk.NativePlayer) return;
    final lowPerformance = _lowPerformanceMode;
    for (final entry in _streamingMpvProperties(
      lowPerformance: lowPerformance,
    ).entries) {
      try {
        await platform.setProperty(entry.key, entry.value);
      } catch (_) {}
    }
    try {
      final cacheDirectory = await _managedCacheDirectory();
      await platform.setProperty('cache-dir', cacheDirectory.path);
    } catch (_) {}
    await _applyAudioFilters(ref.read(playbackSettingsProvider));
  }

  Future<void> _applyMpvPerformanceSettings(bool lowPerformance) async {
    final platform = _player?.platform;
    if (platform is! mk.NativePlayer) return;
    final properties = _streamingMpvProperties(lowPerformance: lowPerformance);
    for (final key in _runtimeMpvPerformanceKeys) {
      try {
        await platform.setProperty(key, properties[key]!);
      } catch (_) {}
    }
  }

  Future<void> _applyPlaybackSettings(PlaybackSettings settings) async {
    final player = _player;
    if (player == null) return;
    try {
      await player.setRate(settings.playbackSpeed);
    } catch (_) {}
    await _applyAudioFilters(settings);
  }

  Future<void> _applyAudioFilters(PlaybackSettings settings) async {
    final player = _player;
    final platform = player?.platform;
    if (platform is! mk.NativePlayer) return;

    final af = _shouldBypassAudioFilters(state.source)
        ? ''
        : buildAudioFilterChain(
            equalizerEnabled: settings.equalizerEnabled,
            equalizerGains: settings.equalizerGains,
            volumeLevelingEnabled: settings.volumeLevelingEnabled,
          );
    try {
      await platform.setProperty('af', af);
    } catch (error) {
      debugPrint('BiliTune apply audio filters failed: $error');
    }
  }

  Future<void> _tryBackupSource() async {
    final source = state.source;
    if (source == null || source.backupUrls.isEmpty) return;
    final player = _player;
    if (player == null) return;

    final current = source.url;
    final resumeAt = state.position;
    final candidate = source.backupUrls.firstWhere(
      (url) => url != current,
      orElse: () => source.backupUrls.first,
    );
    if (candidate == current) return;

    try {
      await player.open(
        mk.Media(candidate, httpHeaders: _biliPlaybackHeaders),
        play: true,
      );
      if (resumeAt > Duration.zero) {
        await player.seek(resumeAt);
      }
      state = state.copyWith(
        source: _sourceWithUrl(source, candidate),
        isBuffering: false,
      );
    } catch (error) {
      debugPrint('BiliTune backup stream retry failed: $error');
    }
  }

  /// 串行打开音源：切歌过快时，旧代次的 open 直接跳过，
  /// 只有最新一次切歌能真正改变 mpv 正在播放的流。
  Future<BiliPlaybackSource> _openPlaybackSource(
    BiliPlaybackSource source,
    int generation, {
    Duration? startAt,
  }) async {
    final previous = _sourceOpenChain;
    BiliPlaybackSource? result;
    Object? openError;
    final current = previous.then((_) async {
      if (generation != _playGeneration) {
        result = source;
        return;
      }
      try {
        result = await _doOpenPlaybackSource(
          source,
          generation,
          startAt: startAt,
        );
      } catch (error) {
        openError = error;
      }
    });
    _sourceOpenChain = current;
    await current;
    if (openError != null) throw openError!;
    return result!;
  }

  Future<BiliPlaybackSource> _doOpenPlaybackSource(
    BiliPlaybackSource source,
    int generation, {
    Duration? startAt,
  }) async {
    final player = _ensurePlayer();
    await _playerConfiguration;

    final urls = <String>[
      source.url,
      ...source.backupUrls,
    ].where((url) => url.isNotEmpty).toSet();
    final shouldResume = startAt != null && startAt > Duration.zero;
    Object? lastError;
    for (final url in urls) {
      if (generation != _playGeneration) return source;
      try {
        await player.open(
          mk.Media(
            url,
            httpHeaders: url.startsWith('file:') ? null : _biliPlaybackHeaders,
          ),
          play: true,
        );
        if (generation != _playGeneration) return source;
        RuntimeDiagnostics.instance.event(
          'AUDIO',
          'gen=$generation opened-url-len=${url.length} resume=$shouldResume',
        );
        await _applyPlaybackSettings(ref.read(playbackSettingsProvider));
        if (shouldResume) {
          await player.seek(startAt);
          // mpv 流就绪初期可能把 position 重置为 0，覆盖上面的 seek；
          // duration 首次就绪时补一次 seek，只执行一次，不形成回调递归。
          StreamSubscription<Duration>? guard;
          guard = player.stream.duration.listen((duration) {
            if (duration <= Duration.zero) return;
            guard?.cancel();
            if (generation != _playGeneration) return;
            if (player.state.position < startAt - const Duration(seconds: 3)) {
              unawaited(player.seek(startAt));
            }
          });
          _subscriptions.add(guard);
        }
        return _sourceWithUrl(source, url);
      } catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? StateError('No playable stream URL returned.');
  }

  BiliPlaybackSource _sourceWithUrl(BiliPlaybackSource source, String url) {
    final backupUrls = <String>[source.url, ...source.backupUrls]
        .where((item) => item.isNotEmpty && item != url)
        .toSet()
        .toList(growable: false);
    return BiliPlaybackSource(
      url: url,
      backupUrls: backupUrls,
      qualityId: source.qualityId,
      label: source.label,
      codecs: source.codecs,
      bandwidth: source.bandwidth,
      mimeType: source.mimeType,
      expiresAt: source.expiresAt,
      isLossless: source.isLossless,
    );
  }

  Future<void> playTrack(
    Track track, {
    List<Track>? queue,
    Set<String>? failedTrackIds,
    Duration? startAt,
    bool? fromPlaylist,
  }) async {
    _queueFromPlaylist = fromPlaylist ?? _queueFromPlaylist;
    // 切歌取消上一首未完成的后台缓存下载，避免快速切歌浪费流量。
    final cacheNotifier = ref.read(audioCacheProvider.notifier);
    cacheNotifier.cancelExcept(downloadTrackKey(track));
    final generation = ++_playGeneration;
    final nextQueue = queue ?? state.queue;
    final failedIds = failedTrackIds ?? <String>{};
    final resumeAt = startAt != null && startAt > Duration.zero ? startAt : null;
    // 主动切到另一首且不是恢复断点：清掉上一首的断点。
    if (resumeAt == null && state.track?.id != track.id) {
      _resumeAnchor = null;
      unawaited(_writeResumeAnchor(null));
    }
    state = state.copyWith(
      track: track,
      queue: nextQueue.isEmpty ? <Track>[track] : nextQueue,
      source: null,
      position: resumeAt ?? Duration.zero,
      bufferAhead: Duration.zero,
      isBuffering: true,
      bufferingPercentage: 0,
      mediaDuration: null,
      isPlaying: true,
      liked: false,
      errorMessage: null,
    );
    RuntimeDiagnostics.instance.event(
      'PLAY',
      'gen=$generation id=${track.id} q=${state.queue.length} '
      'shuffle=${state.shuffle} failed=${failedIds.length} '
      'resumeMs=${resumeAt?.inMilliseconds ?? 0}',
    );
    // 手动点播/恢复的曲目要从洗牌待播袋移除，避免一轮内出现两次。
    // 这是附带清理，绝不能中断播放主流程：异常一律吞掉。
    try {
      if (_shuffleBag.isNotEmpty) _shuffleBag.remove(track.id);
    } catch (_) {}
    unawaited(ref.read(libraryProvider.notifier).recordPlayback(track));

    if (!_hasResolvableSource(track)) {
      await _player?.stop();
      if (generation != _playGeneration) return;
      failedIds.add(track.id);
      _fallbackToNextTrack(failedIds, '当前内容没有可播放源');
      return;
    }

    Object? lastError;
    for (var attempt = 0; attempt <= _sourceRetryDelays.length; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(_sourceRetryDelays[attempt - 1]);
        // 退避期间用户可能已切歌或暂停，放弃本次重试，避免后台偷偷换曲。
        if (generation != _playGeneration) return;
        if (state.track?.id != track.id || !state.isPlaying) return;
      }
      try {
        final settings = ref.read(playbackSettingsProvider);
        final cacheNotifier = ref.read(audioCacheProvider.notifier);
        final downloaded = findCompletedDownload(
          ref.read(downloadQueueProvider),
          track,
        );
        final localPath = downloaded?.savePath;
        String? localFilePath;
        if (localPath != null && localPath.isNotEmpty) {
          if (File(localPath).existsSync()) {
            localFilePath = localPath;
          } else {
            debugPrint(
              'BiliTune downloaded file missing, falling back to network: '
              '$localPath',
            );
          }
        }
        // 优先级：已完成下载 > 未过期音频缓存 > 网络。
        localFilePath ??= await cacheNotifier.cachedPathFor(
          track,
          qualityName: settings.audioQuality.name,
        );
        if (generation != _playGeneration) return;
        final source = await ref.read(biliMusicRepositoryProvider)
            .resolvePlaybackSource(
              track,
              quality: settings.audioQuality,
              localFilePath: localFilePath,
            );
        // 解析期间又切了歌：旧请求的 URL 绝不能再去 open，
        // 否则 mpv 会被拉回旧流，而播放栏停在新曲。
        if (generation != _playGeneration) return;
        RuntimeDiagnostics.instance.event(
          'PLAY',
          'gen=$generation resolved=${source.url.length} '
          'backups=${source.backupUrls.length} cached=${localFilePath != null}',
        );
        // 走网络时后台落盘完整音频：歌单歌曲长期保留，临时听歌 30 天。
        if (localFilePath == null && source.url.startsWith('http')) {
          unawaited(
            cacheNotifier.cacheSource(
              track,
              source,
              permanent: _queueFromPlaylist || cacheNotifier.isPermanent(track),
              qualityName: settings.audioQuality.name,
            ),
          );
        }
        final openedSource = await _openPlaybackSource(
          source,
          generation,
          startAt: resumeAt,
        );
        if (generation != _playGeneration) return;
        state = state.copyWith(
          source: openedSource,
          isBuffering: false,
          errorMessage: null,
        );
        RuntimeDiagnostics.instance.event(
          'PLAY',
          'gen=$generation opened=${openedSource.url.length}',
        );
        await _applyAudioFilters(ref.read(playbackSettingsProvider));
        return;
      } catch (error) {
        if (generation != _playGeneration) return;
        lastError = error;
        debugPrint(
          'BiliTune resolve source failed (attempt ${attempt + 1}/'
          '${_sourceRetryDelays.length + 1}) track=${track.id}: $error',
        );
      }
    }

    if (generation != _playGeneration) return;
    failedIds.add(track.id);
    _fallbackToNextTrack(
      failedIds,
      lastError?.toString() ?? '无法解析播放源',
    );
  }

  /// 音源重试耗尽后切下一首；整轮队列都失败才置暂停，避免无限切歌。
  void _fallbackToNextTrack(Set<String> failedIds, String reason) {
    debugPrint('BiliTune source failed, fallback to next track: $reason');
    RuntimeDiagnostics.instance.event(
      'NEXT',
      'fallback triggered reason=${reason.substring(0, reason.length.clamp(0, 80))} '
      'failed=${failedIds.length}',
    );
    next(failedTrackIds: failedIds, source: 'fallback');
  }

  /// 无论当前是否在播放都暂停（睡眠定时到点用，避免 togglePlay 误恢复）。
  Future<void> pause() async {
    if (state.source != null) {
      _captureResumeAnchor(state);
      if (state.isPlaying) await _ensurePlayer().pause();
      return;
    }
    if (state.isPlaying) {
      state = state.copyWith(isPlaying: false, isBuffering: false);
    }
  }

  Future<void> togglePlay() async {
    if (state.source != null) {
      await _ensurePlayer().playOrPause();
      return;
    }
    if (state.track == null) return;
    if (state.isPlaying) {
      state = state.copyWith(isPlaying: false, isBuffering: false);
      return;
    }
    await _resumePlaybackState(state.copyWith(isPlaying: true));
  }

  /// 启动睡眠定时。minutes 会被夹到 1~240，重复调用会重设倒计时的起点。
  /// 只生效一次：到点暂停后自动归零，不写入持久化设置。
  void startSleepTimer(int minutes) {
    final clamped = minutes.clamp(1, 240);
    final total = Duration(minutes: clamped);
    final deadline = DateTime.now().add(total);

    _sleepTimer?.cancel();
    _sleepTotal = total;
    _sleepDeadline = deadline;
    ref.read(sleepTimerProvider.notifier).update(
      isActive: true,
      totalMinutes: clamped,
      remaining: total,
    );
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tickSleepTimer();
    });
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    _sleepTotal = Duration.zero;
    ref.read(sleepTimerProvider.notifier).reset();
  }

  void _tickSleepTimer() {
    final deadline = _sleepDeadline;
    if (deadline == null) return;
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      // 先落暂停，再归零状态；顺序颠倒会让 UI 短暂显示"仍在倒计时但已停"。
      unawaited(pause());
      cancelSleepTimer();
      return;
    }
    ref.read(sleepTimerProvider.notifier).update(
      isActive: true,
      totalMinutes: _sleepTotal.inMinutes,
      remaining: remaining,
    );
  }

  Future<void> seek(Duration position) async {
    state = state.copyWith(position: position);
    _captureResumeAnchor(state);
    if (state.source != null) {
      await _ensurePlayer().seek(position);
    }
  }

  void seekFraction(double fraction) {
    final next = Duration(
      milliseconds: (state.duration.inMilliseconds * fraction.clamp(0.0, 1.0))
          .round(),
    );
    unawaited(seek(next));
  }

  void next({
    Set<String>? failedTrackIds,
    String source = 'unknown',
  }) {
    final queue = state.queue;
    if (queue.isEmpty) return;
    final currentIndex = queue.indexWhere((item) => item.id == state.track?.id);
    final failedCount = failedTrackIds?.length ?? 0;
    RuntimeDiagnostics.instance.event(
      'NEXT',
      'src=$source shuffle=${state.shuffle} repeat=${state.repeat.name} '
      'q=${queue.length} cur=$currentIndex/${state.track?.id ?? '-'} '
      'failed=$failedCount',
    );
    if (currentIndex < 0) {
      RuntimeDiagnostics.instance.event('NEXT', 'src=$source curMissing -> queue.first');
      _playCandidate(queue.first, queue, failedTrackIds);
      return;
    }
    var nextIndex = (currentIndex + 1) % queue.length;
    try {
      if (state.shuffle) {
        nextIndex = _shuffleQueueIndex(queue, state.track?.id, failedTrackIds);
      }
      if (nextIndex < 0 || nextIndex >= queue.length) {
        throw RangeError.index(nextIndex, queue, 'nextIndex');
      }
    } catch (error) {
      final message = error.toString();
      RuntimeDiagnostics.instance.event(
        'SHUF',
        'index-error=${message.substring(0, message.length.clamp(0, 200))} '
        'fallback=sequential cur=$currentIndex bag=${_shuffleBag.length}',
      );
      nextIndex = (currentIndex + 1) % queue.length;
    }
    RuntimeDiagnostics.instance.event(
      'NEXT',
      'src=$source pick=$nextIndex/${queue[nextIndex].id} '
      'title=${queue[nextIndex].title.substring(0, queue[nextIndex].title.length.clamp(0, 24))} '
      'bagLeft=${_shuffleBag.length}',
    );
    if (state.repeat == PlayRepeatMode.off &&
        currentIndex == queue.length - 1) {
      state = state.copyWith(
        isPlaying: false,
        isBuffering: false,
        position: state.duration,
      );
      return;
    }
    _playCandidate(queue[nextIndex], queue, failedTrackIds);
  }

  /// 失败链回退时跳过已失败曲目；整轮都失败才置暂停，防止无限切歌。
  void _playCandidate(
    Track candidate,
    List<Track> queue,
    Set<String>? failedTrackIds,
  ) {
    final failed = failedTrackIds;
    if (failed != null && failed.contains(candidate.id)) {
      final start = queue.indexWhere((item) => item.id == candidate.id);
      RuntimeDiagnostics.instance.event(
        'NEXT',
        'fallback hit failed candidate=${candidate.id} start=$start '
        'failed=${failed.length}',
      );
      if (start >= 0) {
        for (var i = 1; i < queue.length; i++) {
          final alternative = queue[(start + i) % queue.length];
          if (!failed.contains(alternative.id)) {
            RuntimeDiagnostics.instance.event(
              'NEXT',
              'fallback scan skipped=${i - 1} -> $i/${alternative.id} '
              'failed=${failed.length}',
            );
            unawaited(
              playTrack(
                alternative,
                queue: queue,
                failedTrackIds: failed,
                fromPlaylist: _queueFromPlaylist,
              ),
            );
            return;
          }
        }
      }
      state = state.copyWith(
        isPlaying: false,
        isBuffering: false,
        errorMessage: '队列中的曲目均无法播放',
      );
      return;
    }
    unawaited(
      playTrack(
        candidate,
        queue: queue,
        failedTrackIds: failed,
        fromPlaylist: _queueFromPlaylist,
      ),
    );
  }

  void previous() {
    final queue = state.queue;
    if (queue.isEmpty) return;
    final currentIndex = queue.indexWhere((item) => item.id == state.track?.id);
    if (currentIndex < 0) {
      unawaited(
        playTrack(
          queue.first,
          queue: queue,
          fromPlaylist: _queueFromPlaylist,
        ),
      );
      return;
    }
    if (state.position > const Duration(seconds: 3)) {
      unawaited(seek(Duration.zero));
      return;
    }
    final previousIndex = (currentIndex - 1 + queue.length) % queue.length;
    unawaited(
      playTrack(
        queue[previousIndex],
        queue: queue,
        fromPlaylist: _queueFromPlaylist,
      ),
    );
  }

  Future<void> _resumePlaybackState(PlaybackState snapshot) async {
    final track = snapshot.track;
    if (track == null) return;
    final resumeAt = resumePositionFor(_resumeAnchor, track.id) ??
        (snapshot.position > Duration.zero ? snapshot.position : null);
    final volume = snapshot.volume;
    final shuffle = snapshot.shuffle;
    final repeat = snapshot.repeat;
    final liked = snapshot.liked;
    final queue = snapshot.queue.isEmpty ? <Track>[track] : snapshot.queue;

    await playTrack(
      track,
      queue: queue,
      startAt: resumeAt,
      fromPlaylist: _queueFromPlaylist,
    );
    await _applyPlaybackSettings(ref.read(playbackSettingsProvider));
    setVolume(volume);
    state = state.copyWith(shuffle: shuffle, repeat: repeat, liked: liked);
  }

  /// 洗牌队列推进：一轮内每曲恰好一次，播完重洗。
  ///
  /// [failed] 里的曲从待播袋跳过；整轮都失败时才退回顺序索引，避免死循环。
  int _shuffleQueueIndex(
    List<Track> queue,
    String? currentId,
    Set<String>? failed,
  ) {
    if (queue.length <= 1) return 0;
    final ids = queue.map((track) => track.id).toList(growable: false);
    final idSet = ids.toSet();

    // 队列增删/切歌单后签名变化，重建洗牌袋。
    if (_shuffleBag.isEmpty || !sameStringSet(_shuffleQueueIds, idSet)) {
      _shuffleBag = buildShuffleQueue(
        ids,
        _random,
        avoidFirst: _shuffleLastTail,
      );
      _shuffleQueueIds = idSet;
      RuntimeDiagnostics.instance.event(
        'SHUF',
        'rebuild round size=${_shuffleBag.length} avoid=$_shuffleLastTail '
        'excluded=${failed?.length ?? 0}',
      );
    }

    // 弹出第一首可播的：跳过当前曲和失败链。
    while (_shuffleBag.isNotEmpty) {
      final id = _shuffleBag.removeAt(0);
      if (id == currentId) continue;
      if (failed != null && failed.contains(id)) continue;
      final index = queue.indexWhere((track) => track.id == id);
      if (index < 0) continue;
      if (_shuffleBag.isEmpty) _shuffleLastTail = id;
      return index;
    }

    // 袋空：整轮都失败，重洗一轮并排除失败曲再试。
    _shuffleBag = buildShuffleQueue(
      ids,
      _random,
      avoidFirst: _shuffleLastTail,
      exclude: failed,
    );
    _shuffleQueueIds = idSet;
    RuntimeDiagnostics.instance.event(
      'SHUF',
      'retry rebuild after all failed size=${_shuffleBag.length} '
      'excluded=${failed?.length ?? 0}',
    );
    while (_shuffleBag.isNotEmpty) {
      final id = _shuffleBag.removeAt(0);
      if (id == currentId) continue;
      final index = queue.indexWhere((track) => track.id == id);
      if (index >= 0) {
        if (_shuffleBag.isEmpty) _shuffleLastTail = id;
        return index;
      }
    }

    // 兜底：队列里只有当前曲或全部失败，退回顺序下一首。
    final currentIndex = queue.indexWhere((track) => track.id == currentId);
    return currentIndex < 0 ? 0 : (currentIndex + 1) % queue.length;
  }

  void setPlayMode(PlayMode mode) {
    final flags = playbackFlagsForMode(mode);
    state = state.copyWith(shuffle: flags.shuffle, repeat: flags.repeat);
  }

  void cyclePlayMode() {
    final order = PlayMode.values;
    setPlayMode(order[(state.playMode.index + 1) % order.length]);
  }

  void setVolume(double value) {
    final volume = value.clamp(0.0, 1.0);
    state = state.copyWith(volume: volume);
    if (state.source != null) {
      unawaited(_ensurePlayer().setVolume(volume * 100));
    }
  }

  void toggleLike() => state = state.copyWith(liked: !state.liked);

  void setLiked(bool value) => state = state.copyWith(liked: value);

  bool _hasResolvableSource(Track track) {
    return track.sourceUrl != null ||
        track.bvid != null ||
        track.aid != null ||
        track.audioId != null;
  }

  void _syncSystemMediaThrottled(
    PlaybackState? previous,
    PlaybackState playback,
  ) {
    if (_shouldSyncSystemMediaImmediately(previous, playback)) {
      _systemMediaSyncTimer?.cancel();
      _systemMediaSyncTimer = null;
      _syncSystemMediaNow(playback);
      return;
    }

    final now = DateTime.now();
    final last = _lastSystemMediaSyncAt;
    final interval = _effectiveSystemMediaSyncInterval;
    if (last == null || now.difference(last) >= interval) {
      _syncSystemMediaNow(playback);
      return;
    }

    _systemMediaSyncTimer ??= Timer(
      interval - now.difference(last),
      () {
        _systemMediaSyncTimer = null;
        _syncSystemMediaNow(state);
      },
    );
  }

  bool _shouldSyncSystemMediaImmediately(
    PlaybackState? previous,
    PlaybackState playback,
  ) {
    if (previous == null) return true;
    return previous.track?.id != playback.track?.id ||
        _queueChanged(previous.queue, playback.queue) ||
        previous.isPlaying != playback.isPlaying ||
        previous.isBuffering != playback.isBuffering ||
        previous.mediaDuration != playback.mediaDuration ||
        previous.shuffle != playback.shuffle ||
        previous.repeat != playback.repeat ||
        previous.errorMessage != playback.errorMessage;
  }

  void _syncSystemMediaNow(PlaybackState playback) {
    _lastSystemMediaSyncAt = DateTime.now();
    SystemMediaControls.instance.sync(
      track: playback.track,
      queue: playback.queue,
      isPlaying: playback.isPlaying,
      isBuffering: playback.isBuffering,
      position: playback.position,
      duration: playback.duration,
      bufferedPosition: playback.bufferedPosition,
      shuffle: playback.shuffle,
      repeatMode: playback.repeat.name,
      errorMessage: playback.errorMessage,
    );
  }

  String _queueKey(List<Track> queue) =>
      queue.map((track) => track.id).join('\u001f');
}

final playbackProvider = NotifierProvider<PlaybackNotifier, PlaybackState>(
  PlaybackNotifier.new,
);

final nowPlayingLyricsProvider = FutureProvider<List<LyricLine>>((ref) async {
  if (_skipNetworkBootstrap) return const <LyricLine>[];
  final track = ref.watch(playbackProvider.select((state) => state.track));
  final sourcePreference = ref.watch(
    playbackSettingsProvider.select((state) => state.lyricsSourcePreference),
  );
  if (track == null) return const <LyricLine>[];
  final local = ref.read(appLocalStoreProvider);
  final cacheKey = '${sourcePreference.name}:${track.id}';
  final cached = await local.readLyricsCache(cacheKey);
  if (cached != null) return cached;
  final lines = await ref
      .read(biliMusicRepositoryProvider)
      .trackLyrics(track, sourcePreference: sourcePreference);
  unawaited(local.saveLyricsCache(cacheKey, lines));
  return lines;
});

final nowPlayingRelatedProvider = FutureProvider<List<Track>>((ref) async {
  if (_skipNetworkBootstrap) return const <Track>[];
  final track = ref.watch(playbackProvider.select((state) => state.track));
  if (track == null) return const <Track>[];
  return ref.read(biliMusicRepositoryProvider).relatedTracks(track);
});
