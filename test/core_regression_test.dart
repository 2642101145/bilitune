import 'dart:io' show Platform;
import 'dart:math' show Random;

import 'package:bilitune/core/audio/equalizer_filter.dart';
import 'package:bilitune/core/theme/app_colors.dart';
import 'package:bilitune/core/theme/app_theme.dart';
import 'package:bilitune/core/utils/shuffle_queue.dart';
import 'package:bilitune/core/platform/single_instance.dart';
import 'package:bilitune/core/network/bili_api_endpoints.dart';
import 'package:bilitune/core/network/bili_cookie_store.dart';
import 'package:bilitune/core/network/bili_wbi_signer.dart';
import 'package:bilitune/data/local/app_local_store.dart';
import 'package:bilitune/data/models/models.dart';
import 'package:bilitune/data/repositories/bili_music_repository.dart';
import 'package:bilitune/data/services/bili_api_service.dart';
import 'package:bilitune/data/services/github_release_service.dart';
import 'package:bilitune/state/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  group('Track.copyWith', () {
    test('can clear nullable identity and source fields', () {
      final expiresAt = DateTime(2026, 1, 1);
      final track = Track(
        id: 'track-1',
        title: 'Song',
        artist: 'Artist',
        duration: const Duration(minutes: 3),
        type: ContentType.video,
        gradientSeed: 7,
        coverUrl: 'https://example.com/cover.jpg',
        bvid: 'BV1234567890',
        aid: 1,
        cid: 2,
        audioId: 3,
        webUrl: Uri.parse('https://www.bilibili.com/video/BV1234567890'),
        sourceUrl: 'https://example.com/audio.m4s',
        sourceExpiresAt: expiresAt,
      );

      final cleared = track.copyWith(
        coverUrl: null,
        bvid: null,
        aid: null,
        cid: null,
        audioId: null,
        webUrl: null,
        sourceUrl: null,
        sourceExpiresAt: null,
      );

      expect(cleared.coverUrl, isNull);
      expect(cleared.bvid, isNull);
      expect(cleared.aid, isNull);
      expect(cleared.cid, isNull);
      expect(cleared.audioId, isNull);
      expect(cleared.webUrl, isNull);
      expect(cleared.sourceUrl, isNull);
      expect(cleared.sourceExpiresAt, isNull);
      expect(cleared.title, track.title);
    });
  });

  group('BiliCookieStore', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('saves, reads, and clears credentials', () async {
      final store = BiliCookieStore(SharedPreferencesAsync());

      await store.saveManualCookieHeader(
        'SESSDATA=session; bili_jct=csrf; DedeUserID=123',
      );

      final credential = await store.readCredential();
      expect(credential?.sessdata, 'session');
      expect(credential?.biliJct, 'csrf');
      expect(credential?.mid, 123);
      expect(await store.readCookieHeader(), contains('SESSDATA=session'));

      await store.clearCredential();

      expect(await store.readCredential(), isNull);
      expect(await store.readCookieHeader(), isEmpty);
    });
  });

  group('UpdateRepository', () {
    test('points to the fork repository, not the upstream one', () {
      expect(GithubRepositoryConfig.owner, '2642101145');
      expect(GithubRepositoryConfig.name, 'bilitune');
      expect(
        GithubRepositoryConfig.apiBase,
        'https://api.github.com/repos/2642101145/bilitune',
      );
      expect(
        GithubRepositoryConfig.htmlUrl,
        'https://github.com/2642101145/bilitune',
      );
      expect(
        GithubRepositoryConfig.releasesUrl,
        'https://github.com/2642101145/bilitune/releases/latest',
      );
    });

    test('turns GitHub rate-limit errors into actionable text', () {
      final limited = DioException(
        requestOptions: RequestOptions(path: '/releases/latest'),
        response: Response<String>(
          requestOptions: RequestOptions(path: '/releases/latest'),
          statusCode: 403,
        ),
      );
      final message = describeUpdateError(limited);
      expect(message, contains('访问过于频繁'));
      expect(message, contains('打开下载页'));
      expect(message, isNot(contains('DioException')));
      expect(describeUpdateError(StateError('boom')), '检查更新失败，请稍后重试。');
    });
  });

  group('ReleaseVersion', () {
    test('parses tags with v prefix and build metadata', () {
      expect(ReleaseVersion.parse('v1.2.3+4').toString(), '1.2.3');
      expect(ReleaseVersion.parse('1.2.3-beta').toString(), '1.2.3');
    });

    test('compares remote versions against current app version', () {
      expect(
        isRemoteReleaseNewer(currentVersion: '1.2.3', remoteTag: 'v1.2.4'),
        isTrue,
      );
      expect(
        isRemoteReleaseNewer(currentVersion: '1.2.3', remoteTag: 'v1.2.3'),
        isFalse,
      );
      expect(
        isRemoteReleaseNewer(currentVersion: '1.2.3', remoteTag: 'v1.2.2'),
        isFalse,
      );
    });
  });

  group('ThemeAccent', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('keeps default Bilibili brand tokens unchanged', () {
      expect(ThemeAccent.values.length, 6);
      final dark = BiliColors.forAccent(
        ThemeAccent.bilibili,
        Brightness.dark,
      );
      final light = BiliColors.forAccent(
        ThemeAccent.bilibili,
        Brightness.light,
      );
      expect(dark.brand, BiliColors.dark.brand);
      expect(dark.brandLight, BiliColors.dark.brandLight);
      expect(dark.brandDark, BiliColors.dark.brandDark);
      expect(light.brand, BiliColors.light.brand);
      expect(light.brandLight, BiliColors.light.brandLight);
      expect(light.brandDark, BiliColors.light.brandDark);
    });

    test('maps each preset into dark and light AppTheme extensions', () {
      for (final accent in ThemeAccent.values) {
        final dark = AppTheme.dark(accent).extension<BiliColors>()!;
        final light = AppTheme.light(accent).extension<BiliColors>()!;
        expect(dark.brand, accent.dark);
        expect(light.brand, accent.light);
        expect(dark.brandLight != dark.brand, isTrue);
        expect(dark.brandDark != dark.brand, isTrue);
        expect(light.brandLight != light.brand, isTrue);
        expect(light.brandDark != light.brand, isTrue);
      }
      expect(
        AppTheme.dark().extension<BiliColors>()!.brand,
        BiliColors.dark.brand,
      );
    });

    test('decodes saved accents and falls back to bilibili', () {
      expect(decodeThemeAccent(null), ThemeAccent.bilibili);
      expect(decodeThemeAccent('unknown'), ThemeAccent.bilibili);
      for (final accent in ThemeAccent.values) {
        expect(decodeThemeAccent(encodeThemeAccent(accent)), accent);
      }
    });

    test('persists selection and honours bootstrap without async overwrite',
        () async {
      final store = AppLocalStore(SharedPreferencesAsync());
      await store.saveThemeAccent('green');
      final container = ProviderContainer(
        overrides: [
          themeAccentBootstrapProvider.overrideWithValue(ThemeAccent.green),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(themeAccentProvider), ThemeAccent.green);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(themeAccentProvider), ThemeAccent.green);

      container.read(themeAccentProvider.notifier).set(ThemeAccent.blue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(themeAccentProvider), ThemeAccent.blue);
      expect(await store.readThemeAccent(), 'blue');
    });
  });

  group('ThemeMode', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('defaults to system and decodes legacy saved values', () {
      expect(decodeThemeMode(null), ThemeMode.system);
      expect(decodeThemeMode('system'), ThemeMode.system);
      expect(decodeThemeMode('light'), ThemeMode.light);
      expect(decodeThemeMode('dark'), ThemeMode.dark);
      expect(decodeThemeMode('unknown'), ThemeMode.system);
      expect(encodeThemeMode(ThemeMode.system), 'system');
      expect(encodeThemeMode(ThemeMode.light), 'light');
      expect(encodeThemeMode(ThemeMode.dark), 'dark');
      expect(ThemeMode.system.label, '跟随系统');
      expect(ThemeMode.light.label, '浅色');
      expect(ThemeMode.dark.label, '深色');
    });

    test('cycles system -> light -> dark -> system and persists', () async {
      final container = ProviderContainer(
        overrides: [
          themeModeBootstrapProvider.overrideWithValue(ThemeMode.system),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(themeModeProvider.notifier);

      expect(container.read(themeModeProvider), ThemeMode.system);
      notifier.cycle();
      expect(container.read(themeModeProvider), ThemeMode.light);
      notifier.cycle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      notifier.cycle();
      expect(container.read(themeModeProvider), ThemeMode.system);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        await AppLocalStore(SharedPreferencesAsync()).readThemeMode(),
        'system',
      );
    });

    test('bootstrap wins over async load and avoids first-frame flash', () async {
      final store = AppLocalStore(SharedPreferencesAsync());
      await store.saveThemeMode('dark');
      final container = ProviderContainer(
        overrides: [
          themeModeBootstrapProvider.overrideWithValue(ThemeMode.dark),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.dark);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    test('loads saved theme when bootstrap is unavailable', () async {
      final store = AppLocalStore(SharedPreferencesAsync());
      await store.saveThemeMode('light');
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), ThemeMode.system);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(themeModeProvider), ThemeMode.light);
    });
  });

  group('PlaybackSettings', () {
    test('persists immersive fullscreen preference', () {
      const settings = PlaybackSettings(immersiveFullscreen: true);
      final restored = PlaybackSettings.fromJson(settings.toJson());
      expect(restored.immersiveFullscreen, isTrue);
      expect(
        PlaybackSettings.fromJson(<String, dynamic>{})
            .immersiveFullscreen,
        isFalse,
      );
    });

    test('persists volume leveling preference', () {
      const settings = PlaybackSettings(volumeLevelingEnabled: true);
      final restored = PlaybackSettings.fromJson(settings.toJson());
      expect(restored.volumeLevelingEnabled, isTrue);
      expect(
        PlaybackSettings.fromJson(<String, dynamic>{})
            .volumeLevelingEnabled,
        isFalse,
      );
    });

    test('low performance mode uses device default until explicitly saved', () {
      expect(
        PlaybackSettings.fromJson(
          <String, dynamic>{},
          lowPerformanceDefault: true,
        ).lowPerformanceMode,
        isTrue,
      );
      expect(
        PlaybackSettings.fromJson(
          <String, dynamic>{},
          lowPerformanceDefault: false,
        ).lowPerformanceMode,
        isFalse,
      );
      // 用户手动关闭后，即使设备仍判定为低端也保持关闭。
      expect(
        PlaybackSettings.fromJson(
          <String, dynamic>{'lowPerformanceMode': false},
          lowPerformanceDefault: true,
        ).lowPerformanceMode,
        isFalse,
      );
      expect(
        PlaybackSettings.fromJson(
          <String, dynamic>{'lowPerformanceMode': true},
          lowPerformanceDefault: false,
        ).lowPerformanceMode,
        isTrue,
      );
      final restored = PlaybackSettings.fromJson(
        const PlaybackSettings(lowPerformanceMode: true).toJson(),
      );
      expect(restored.lowPerformanceMode, isTrue);
    });

    test('persists and clamps equalizer settings', () {
      final gains = List<double>.filled(equalizerFrequencies.length, 20);
      gains[0] = 3;
      final settings = PlaybackSettings(
        equalizerEnabled: true,
        equalizerPreset: EqualizerPreset.custom,
        equalizerGains: gains,
      );

      final restored = PlaybackSettings.fromJson(settings.toJson());
      expect(restored.equalizerEnabled, isTrue);
      expect(restored.equalizerPreset, EqualizerPreset.custom);
      expect(restored.equalizerGains.length, equalizerFrequencies.length);
      expect(restored.equalizerGains.first, 3);
      expect(restored.equalizerGains.last, equalizerGainMax);
    });
  });

  group('WindowsSingleInstance', () {
    test('lock port stays exclusive until released', () async {
      const testPort = 47629;
      await WindowsSingleInstance.releaseForTest();

      final first = await WindowsSingleInstance.acquire(port: testPort);
      if (!Platform.isWindows) {
        expect(first, isNull);
        return;
      }

      expect(first, isNotNull);
      expect(
        await WindowsSingleInstance.acquire(port: testPort),
        isNull,
      );

      await WindowsSingleInstance.releaseForTest();
      expect(
        await WindowsSingleInstance.acquire(port: testPort),
        isNotNull,
      );
      await WindowsSingleInstance.releaseForTest();
    });
  });

  group('EqualizerFilter', () {
    test('builds one equalizer band per ISO frequency', () {
      final gains = List<double>.filled(equalizerFrequencies.length, 0);
      gains[3] = 4;

      final af = buildEqualizerAf(gains);
      final parts = af.split(',');

      expect(af, startsWith('lavfi=['));
      expect(af, endsWith(']'));
      expect(parts.length, equalizerFrequencies.length);
      expect(parts[3], contains('f=250'));
      expect(parts[3], contains('g=4.0'));
      expect(buildEqualizerAf(const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), isEmpty);
    });

    test('keeps legacy EQ chain regardless of deprecated volume flag', () {
      final gains = List<double>.filled(equalizerFrequencies.length, 0);
      gains[3] = 4;

      for (final enabled in <bool>[false, true]) {
        final chain = buildAudioFilterChain(
          volumeLevelingEnabled: enabled,
          equalizerEnabled: true,
          equalizerGains: gains,
        );
        expect(chain, buildEqualizerAf(gains));
        expect(chain, isNot(contains('loudnorm')));
        expect(chain, isNot(contains('alimiter')));
      }
    });

    test('returns empty chain when EQ is off or flat', () {
      final flat = List<double>.filled(equalizerFrequencies.length, 0);
      expect(
        buildAudioFilterChain(
          volumeLevelingEnabled: true,
          equalizerEnabled: true,
          equalizerGains: flat,
        ),
        isEmpty,
      );
      expect(
        buildAudioFilterChain(
          volumeLevelingEnabled: true,
          equalizerEnabled: false,
          equalizerGains: flat,
        ),
        isEmpty,
      );
    });
  });

  group('BiliMusicRepository.favoriteFolderTracks', () {
    Map<int, Map<String, dynamic>> buildPages({int totalPages = 3}) {
      final pages = <int, Map<String, dynamic>>{};
      for (var p = 1; p <= totalPages; p++) {
        final items = <Map<String, dynamic>>[];
        for (var i = 0; i < 20; i++) {
          final index = (p - 1) * 20 + i;
          items.add(<String, dynamic>{
            'bvid': 'BV${index.toString().padLeft(9, '0')}',
            'id': index + 1,
            'title': 'Track $index',
          });
        }
        if (p == 2) {
          // 模拟翻页边界重复，验证去重。
          items[0] = <String, dynamic>{
            'bvid': 'BV${19.toString().padLeft(9, '0')}',
            'id': 20,
            'title': 'Dup',
          };
        }
        pages[p] = <String, dynamic>{
          'medias': items,
          'has_more': p < totalPages ? 1 : 0,
          'next': p < totalPages ? p + 1 : 0,
          'info': <String, dynamic>{'media_count': totalPages * 20},
        };
      }
      return pages;
    }

    BiliMusicRepository repositoryWith(
      Map<int, Map<String, dynamic>> pages,
      List<int> requestedPages,
    ) {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final pn =
                int.tryParse(options.uri.queryParameters['pn'] ?? '') ?? 1;
            requestedPages.add(pn);
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{
                  'code': 0,
                  'data': pages[pn] ??
                      <String, dynamic>{'medias': <dynamic>[]},
                },
              ),
            );
          },
        ),
      );
      return BiliMusicRepository(
        BiliApiService(
          dio,
          BiliCookieStore(SharedPreferencesAsync()),
          BiliWbiSigner(dio),
        ),
      );
    }

    test('loads all pages, keeps order and de-duplicates overlaps', () async {
      final requested = <int>[];
      final repo = repositoryWith(buildPages(), requested);

      final tracks = await repo.favoriteFolderTracks(42);

      expect(requested, <int>[1, 2, 3]);
      expect(tracks.length, 59);
      expect(tracks.first.title, 'Track 0');
      expect(tracks.last.title, 'Track 59');
      expect(tracks.map((track) => track.bvid).toSet().length, 59);
    });

    test('fetchAll false keeps the legacy single-page behaviour', () async {
      final requested = <int>[];
      final repo = repositoryWith(buildPages(), requested);

      final tracks = await repo.favoriteFolderTracks(42, fetchAll: false);

      expect(requested, <int>[1]);
      expect(tracks.length, 20);
    });

    test('reads has_more from page_info when the API nests pagination', () async {
      final nestedPages = buildPages().map(
        (page, data) => MapEntry<int, Map<String, dynamic>>(
          page,
          <String, dynamic>{
            'medias': data['medias'],
            'page_info': <String, dynamic>{
              'has_more': data['has_more'],
              'next': data['next'],
              'count': 60,
            },
          },
        ),
      );
      final requested = <int>[];
      final repo = repositoryWith(nestedPages, requested);

      final tracks = await repo.favoriteFolderTracks(42);

      expect(requested, <int>[1, 2, 3]);
      expect(tracks.length, 59);
    });
  });

  group('PlayMode', () {
    test('cycles in sequence, loop-all, loop-one, shuffle order', () {
      expect(
        PlayMode.values,
        <PlayMode>[
          PlayMode.sequence,
          PlayMode.loopAll,
          PlayMode.loopOne,
          PlayMode.shuffle,
        ],
      );
    });

    test('maps each mode to compatible shuffle and repeat flags', () {
      expect(
        playbackFlagsForMode(PlayMode.sequence),
        (shuffle: false, repeat: PlayRepeatMode.off),
      );
      expect(
        playbackFlagsForMode(PlayMode.loopAll),
        (shuffle: false, repeat: PlayRepeatMode.all),
      );
      expect(
        playbackFlagsForMode(PlayMode.loopOne),
        (shuffle: false, repeat: PlayRepeatMode.one),
      );
      expect(
        playbackFlagsForMode(PlayMode.shuffle),
        (shuffle: true, repeat: PlayRepeatMode.all),
      );
    });

    test('derives current mode from persisted flags and exposes labels', () {
      expect(const PlaybackState().playMode, PlayMode.sequence);
      expect(
        const PlaybackState(repeat: PlayRepeatMode.all).playMode,
        PlayMode.loopAll,
      );
      expect(
        const PlaybackState(repeat: PlayRepeatMode.one).playMode,
        PlayMode.loopOne,
      );
      expect(
        const PlaybackState(shuffle: true).playMode,
        PlayMode.shuffle,
      );
      expect(PlayMode.sequence.label, '顺序播放');
      expect(PlayMode.loopAll.label, '列表循环');
      expect(PlayMode.loopOne.label, '单曲循环');
      expect(PlayMode.shuffle.label, '随机播放');
    });
  });

  group('SleepTimerState', () {
    test('starts inactive and zeroed so the selector resets after firing', () {
      const state = SleepTimerState();
      expect(state.isActive, isFalse);
      expect(state.totalMinutes, 0);
      expect(state.remaining, Duration.zero);
    });

    test('remaining label shows minutes and seconds', () {
      const active = SleepTimerState(
        isActive: true,
        totalMinutes: 30,
        remaining: Duration(minutes: 12, seconds: 5),
      );
      expect(active.remainingLabel, '还剩 12 分 05 秒');

      const secondsOnly = SleepTimerState(
        isActive: true,
        totalMinutes: 5,
        remaining: Duration(seconds: 45),
      );
      expect(secondsOnly.remainingLabel, '还剩 45 秒');
    });
  });

  group('AppLocalStore media caches', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('keeps device low performance default when stored json has no field', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final store = AppLocalStore(SharedPreferencesAsync());
      await store.savePlaybackSettings(<String, dynamic>{
        'audioQuality': 'high',
      });
      final container = ProviderContainer(
        overrides: [
          playbackSettingsBootstrapProvider.overrideWithValue(
            const PlaybackSettings(lowPerformanceMode: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(playbackSettingsProvider).lowPerformanceMode, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(playbackSettingsProvider).lowPerformanceMode, isTrue);
    });

    test('caches lyrics by key and keeps order/time', () async {
      final store = AppLocalStore(SharedPreferencesAsync());
      expect(await store.readLyricsCache('auto:track-1'), isNull);

      final lines = <LyricLine>[
        const LyricLine(time: Duration.zero, text: '第一行'),
        const LyricLine(time: Duration(seconds: 3, milliseconds: 250), text: '第二行'),
      ];
      await store.saveLyricsCache('auto:track-1', lines);

      final cached = await store.readLyricsCache('auto:track-1');
      expect(cached?.length, 2);
      expect(cached?.first.text, '第一行');
      expect(cached?.last.text, '第二行');
      expect(cached?.last.time, const Duration(seconds: 3, milliseconds: 250));
      expect(await store.readLyricsCache('auto:track-2'), isNull);
    });

    test('caches favorite folder tracks and clears media caches', () async {
      final store = AppLocalStore(SharedPreferencesAsync());
      const track = Track(
        id: 't1',
        title: 'Song',
        artist: 'Singer',
        duration: Duration(minutes: 3),
        type: ContentType.audio,
        gradientSeed: 3,
        coverUrl: 'https://example.com/c.jpg',
        bvid: 'BV1',
      );
      await store.saveFolderTracksCache(42, <Track>[track]);

      final cached = await store.readFolderTracksCache(42);
      expect(cached?.length, 1);
      expect(cached?.first.id, 't1');
      expect(cached?.first.title, 'Song');
      expect(cached?.first.coverUrl, 'https://example.com/c.jpg');
      expect(await store.readFolderTracksCache(43), isNull);

      await store.saveLyricsCache(
        'auto:t1',
        const <LyricLine>[LyricLine(time: Duration.zero, text: 'x')],
      );
      await store.clearMediaCaches();
      expect(await store.readFolderTracksCache(42), isNull);
      expect(await store.readLyricsCache('auto:t1'), isNull);
    });
  });

  group('Mirror config', () {
    test('parses sources and builds proxied download URLs', () {
      final config = MirrorConfig.fromJson(<String, dynamic>{
        'version': 2,
        'sources': <dynamic>[
          <String, dynamic>{
            'id': 'direct',
            'label': '官方源',
            'prefix': '',
          },
          <String, dynamic>{
            'id': 'ghfast',
            'label': 'ghfast 加速',
            'prefix': 'https://ghfast.top/',
          },
        ],
      });
      expect(config.version, 2);
      expect(config.sources.length, 2);

      final original = Uri.parse(
        'https://github.com/2642101145/bilitune/releases/download/v1.0.2/app.apk',
      );
      expect(config.sources.first.buildUrl(original), original);
      expect(
        config.sources.last.buildUrl(original).toString(),
        'https://ghfast.top/$original',
      );
    });

    test('toJson round-trips through fromJson', () {
      final restored = MirrorConfig.fromJson(
        Map<String, dynamic>.from(MirrorConfig.fallback.toJson()),
      );
      expect(restored.sources.length, MirrorConfig.fallback.sources.length);
      expect(restored.sources.first.prefix, '');
      expect(restored.sources.last.id, 'ghproxy');
    });

    test('release asset parses github sha256 digest', () {
      final asset = GithubReleaseAsset.fromJson(<String, dynamic>{
        'name': 'app.apk',
        'browser_download_url': 'https://example.com/app.apk',
        'size': 123,
        'digest': 'sha256:ABCDEF',
      });
      expect(asset.sha256, 'abcdef');
    });

    test('missing digest stays null for direct download', () {
      final asset = GithubReleaseAsset.fromJson(<String, dynamic>{
        'name': 'app.apk',
        'browser_download_url': 'https://example.com/app.apk',
      });
      expect(asset.sha256, isNull);
    });
  });

  group('AppUpdateState download progress', () {
    test('clamps progress into 0..1 and formats the status label', () {
      const state = AppUpdateState(
        isDownloading: true,
        receivedBytes: 50,
        totalBytes: 200,
      );
      expect(state.downloadProgress, 0.25);
      expect(state.label, '下载中 25%');

      const over = AppUpdateState(
        isDownloading: true,
        receivedBytes: 300,
        totalBytes: 200,
      );
      expect(over.downloadProgress, 1.0);

      const unknown = AppUpdateState(
        isDownloading: true,
        receivedBytes: 50,
        totalBytes: 0,
      );
      expect(unknown.downloadProgress, -1.0);
      expect(unknown.label, '下载中...');
    });

    test('reports a completed download as installable', () {
      const state = AppUpdateState(downloadedPath: '/tmp/bilitune.apk');
      expect(state.label, '已下载，点此安装');
      expect(state.downloadedPath, '/tmp/bilitune.apk');
    });
  });

  group('download identity matching', () {
    Track buildTrack({
      ContentType type = ContentType.video,
      String? bvid,
      int? aid,
      int? cid,
      int? audioId,
    }) {
      return Track(
        id: 'track-${bvid ?? aid ?? audioId ?? 'x'}',
        title: 'Song',
        artist: 'Artist',
        duration: const Duration(minutes: 3),
        type: type,
        gradientSeed: 1,
        bvid: bvid,
        aid: aid,
        cid: cid,
        audioId: audioId,
      );
    }

    test('download keys prefer audio id then bvid/cid then bvid then aid', () {
      expect(
        downloadTrackKey(
          buildTrack(type: ContentType.audio, bvid: 'BV1', audioId: 42),
        ),
        'audio:42',
      );
      expect(
        downloadTrackKey(buildTrack(bvid: 'BV1', cid: 9, aid: 7)),
        'video:BV1:9',
      );
      expect(downloadTrackKey(buildTrack(bvid: 'BV1', aid: 7)), 'video:BV1');
      expect(downloadTrackKey(buildTrack(aid: 7)), 'av:7');
    });

    test('completed download lookup matches identity and picks newest task', () {
      final track = buildTrack(bvid: 'BV1', cid: 9, aid: 7);
      final old = DownloadTask.fromTrack(
        track,
        savePath: '/tmp/old.m4a',
      ).copyWith(
        status: DownloadTaskStatus.completed,
        createdAt: DateTime(2026, 1, 1),
      );
      final newer = DownloadTask.fromTrack(
        track,
        savePath: '/tmp/new.m4a',
      ).copyWith(
        status: DownloadTaskStatus.completed,
        createdAt: DateTime(2026, 1, 2),
      );
      final state = DownloadQueueState(tasks: [old, newer]);

      expect(findCompletedDownload(state, track)?.savePath, '/tmp/new.m4a');
      expect(completedDownloadKeys(state), <String>{'video:BV1:9'});
    });
  });

  group('buildShuffleQueue', () {
    test('one round covers every id exactly once', () {
      final ids = List<String>.generate(79, (i) => 'id-$i');
      final bag = buildShuffleQueue(ids, Random(42));

      expect(bag.length, 79);
      expect(bag.toSet().length, 79);
      expect(bag.toSet(), ids.toSet());
    });

    test('avoids repeating previous round tail as the new head', () {
      final ids = List<String>.generate(79, (i) => 'id-$i');
      for (var seed = 0; seed < 200; seed++) {
        final bag = buildShuffleQueue(ids, Random(seed), avoidFirst: 'id-0');
        expect(bag.first, isNot('id-0'));
      }
    });

    test('excludes failed ids and keeps set comparison order-free', () {
      final ids = ['a', 'b', 'c', 'd'];
      final bag = buildShuffleQueue(
        ids,
        Random(7),
        exclude: const <String>{'b', 'd'},
      );
      expect(bag.toSet(), <String>{'a', 'c'});

      expect(
        sameStringSet(ids.toSet(), const <String>{'d', 'c', 'b', 'a'}),
        isTrue,
      );
      expect(sameStringSet(ids.toSet(), const <String>{'a', 'b', 'c'}), isFalse);
    });

    test('shuffle queue is growable so next/playTrack can consume it', () {
      // 回归：曾因 toList(growable:false) 返回定长列表，随机切歌时
      // removeAt(0)/remove(id) 抛 UnsupportedError，导致播放栏更新但音频不动。
      for (final ids in <List<String>>[
        ['a'],
        ['a', 'b'],
        List<String>.generate(79, (i) => 'id-$i'),
      ]) {
        final bag = buildShuffleQueue(ids, Random(3));
        expect(bag, isA<List<String>>());
        while (bag.isNotEmpty) {
          final removed = bag.removeAt(0);
          expect(removed, isA<String>());
        }
        expect(bag, isEmpty);
      }

      final excluded = buildShuffleQueue(
        List<String>.generate(20, (i) => 'id-$i'),
        Random(5),
        exclude: const <String>{'id-1', 'id-2'},
      );
      expect(excluded.remove('id-0'), isTrue);
      expect(excluded.contains('id-1'), isFalse);
    });

    test('avoidFirst handles two-item bag without invalid random range', () {
      final bag = buildShuffleQueue(
        const <String>['a', 'b'],
        Random(0),
        avoidFirst: 'a',
      );
      expect(bag.first, 'b');
      expect(bag.toSet(), <String>{'a', 'b'});
    });

    test('sequential fallback index stays valid and advances the track', () {
      for (var length = 2; length <= 12; length++) {
        for (var current = 0; current < length; current++) {
          final index = (current + 1) % length;
          expect(index, greaterThanOrEqualTo(0));
          expect(index, lessThanOrEqualTo(length - 1));
          expect(index, isNot(current));
        }
      }
    });
  });

  group('Playback resume', () {
    test('anchor round-trips through JSON and rejects invalid payloads', () {
      const anchor = PlaybackResume(
        trackId: 'audio-123',
        position: Duration(seconds: 83, milliseconds: 250),
      );
      expect(PlaybackResume.fromJson(anchor.toJson()), anchor);

      expect(PlaybackResume.fromJson(null), isNull);
      expect(PlaybackResume.fromJson('broken'), isNull);
      expect(PlaybackResume.fromJson(<String, dynamic>{'trackId': ''}), isNull);
      expect(
        PlaybackResume.fromJson(
          <String, dynamic>{'trackId': 'audio-123', 'positionMs': 0},
        ),
        isNull,
      );
    });

    test('resumePositionFor only applies to the saved track', () {
      const anchor = PlaybackResume(
        trackId: 'audio-123',
        position: Duration(minutes: 2),
      );
      expect(resumePositionFor(anchor, 'audio-123'), const Duration(minutes: 2));
      expect(resumePositionFor(anchor, 'audio-456'), isNull);
      expect(resumePositionFor(anchor, null), isNull);
      expect(resumePositionFor(null, 'audio-123'), isNull);
      expect(
        resumePositionFor(
          const PlaybackResume(trackId: 'audio-123', position: Duration.zero),
          'audio-123',
        ),
        isNull,
      );
    });
  });

  group('Audio cache', () {
    test('entry round-trips through JSON and rejects invalid payloads', () {
      final savedAt = DateTime(2026, 12, 26, 8, 0);
      final entry = AudioCacheEntry(
        trackKey: 'audio:12345',
        path: '/cache/audio/song.m4a',
        size: 4096,
        savedAt: savedAt,
        permanent: true,
        qualityName: 'high',
      );
      final encoded = entry.toJson();
      final decoded = AudioCacheEntry.fromJson(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.trackKey, 'audio:12345');
      expect(decoded.path, '/cache/audio/song.m4a');
      expect(decoded.size, 4096);
      expect(decoded.savedAt, savedAt);
      expect(decoded.permanent, isTrue);
      expect(decoded.qualityName, 'high');

      expect(AudioCacheEntry.fromJson(null), isNull);
      expect(
        AudioCacheEntry.fromJson(<String, dynamic>{'trackKey': 'audio:1'}),
        isNull,
      );
    });

    test('temporary cache expires after 30 days while playlist cache never expires', () {
      final savedAt = DateTime(2026, 12, 26, 8, 0);
      final temporary = AudioCacheEntry(
        trackKey: 'audio:1',
        path: '/cache/a.m4a',
        size: 100,
        savedAt: savedAt,
        permanent: false,
      );
      final permanent = temporary.copyWith(permanent: true);

      expect(temporary.isExpiredAt(savedAt.add(audioCacheTtl)), isFalse);
      expect(
        temporary.isExpiredAt(savedAt.add(audioCacheTtl).add(const Duration(milliseconds: 1))),
        isTrue,
      );
      expect(permanent.expiresAt, isNull);
      expect(
        permanent.isExpiredAt(savedAt.add(const Duration(days: 3650))),
        isFalse,
      );
    });

    test('quality mismatch invalidates cached audio and state sums bytes', () {
      final entry = AudioCacheEntry(
        trackKey: 'video:BV1:cid1',
        path: '/cache/b.m4a',
        size: 2048,
        savedAt: DateTime(2026, 12, 26),
        permanent: false,
        qualityName: 'high',
      );
      expect(entry.matchesQuality('high'), isTrue);
      expect(entry.matchesQuality('lossless'), isFalse);
      expect(entry.matchesQuality(null), isTrue);
      expect(AudioCacheState(entries: {'video:BV1:cid1': entry}).totalBytes, 2048);
    });

    test('unfavoriting demotes playlist cache back to a 30-day temporary cache', () {
      final savedAt = DateTime(2026, 1, 1);
      final removedAt = DateTime(2026, 12, 26);
      final permanent = AudioCacheEntry(
        trackKey: 'audio:999',
        path: '/cache/c.m4a',
        size: 1024,
        savedAt: savedAt,
        permanent: true,
        qualityName: 'high',
      );
      final temporary = permanent.asTemporary(removedAt);
      expect(temporary.permanent, isFalse);
      expect(temporary.path, permanent.path);
      expect(temporary.savedAt, removedAt);
      expect(temporary.isExpiredAt(removedAt.add(const Duration(days: 29))), isFalse);
      expect(temporary.isExpiredAt(removedAt.add(audioCacheTtl)), isFalse);
      expect(
        temporary.isExpiredAt(
          removedAt.add(audioCacheTtl).add(const Duration(milliseconds: 1)),
        ),
        isTrue,
      );
    });
  });

  group('歌单批量管理', () {
    test('formats mixed video/audio favorite resource identities', () {
      expect(
        formatFavoriteResources(const <FavoriteResourceRef>[
          (id: 123, type: 2),
          (id: 456, type: 12),
        ]),
        '123:2,456:12',
      );
      expect(formatFavoriteResources(const <FavoriteResourceRef>[]), '');
    });

    test('move/copy endpoints point to B站 v3 resource endpoints', () {
      expect(
        BiliApiEndpoints.favoriteResourceMove.path,
        '/x/v3/fav/resource/move',
      );
      expect(
        BiliApiEndpoints.favoriteResourceCopy.path,
        '/x/v3/fav/resource/copy',
      );
    });

    test('batch move/copy/remove send csrf, mid, src/tar and typed resources in chunks', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final cookieStore = BiliCookieStore(SharedPreferencesAsync());
      await cookieStore.saveManualCookieHeader(
        'SESSDATA=test; bili_jct=CSRF123; DedeUserID=777',
      );
      final calls = <({String path, Map<String, dynamic> form})>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final raw = options.data;
            calls.add((
              path: options.uri.path,
              form: raw is Map
                  ? Map<String, dynamic>.from(raw)
                  : <String, dynamic>{},
            ));
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{'code': 0, 'message': '0', 'data': 0},
              ),
            );
          },
        ),
      );
      final repo = BiliMusicRepository(
        BiliApiService(dio, cookieStore, BiliWbiSigner(dio)),
      );
      final tracks = <Track>[
        for (var i = 1; i <= 25; i++)
          Track(
            id: 'BV$i',
            title: 't$i',
            artist: 'a',
            duration: Duration.zero,
            type: ContentType.video,
            gradientSeed: i,
            aid: 1000 + i,
            favoriteType: 24,
          ),
        Track(
          id: 'au999',
          title: 'audio',
          artist: 'a',
          duration: Duration.zero,
          type: ContentType.audio,
          gradientSeed: 1,
          aid: 999,
          audioId: 999,
          favoriteType: 12,
        ),
      ];

      expect(
        await repo.moveTracksBetweenFavoriteFolders(
          tracks: tracks,
          mid: 777,
          srcMediaId: 11,
          tarMediaId: 22,
        ),
        26,
      );
      expect(calls.length, 2);
      expect(calls.first.path, '/x/v3/fav/resource/move');
      expect(calls.first.form['csrf'], 'CSRF123');
      expect(calls.first.form['mid'], 777);
      expect(calls.first.form['src_media_id'], 11);
      expect(calls.first.form['tar_media_id'], 22);
      expect(calls.first.form['platform'], 'web');
      expect((calls.first.form['resources'] as String).split(',').length, 20);
      expect(
        calls.last.form['resources'],
        '1021:24,1022:24,1023:24,1024:24,1025:24,999:12',
      );

      calls.clear();
      expect(
        await repo.copyTracksBetweenFavoriteFolders(
          tracks: tracks.take(2).toList(),
          mid: 777,
          srcMediaId: 11,
          tarMediaId: 33,
        ),
        2,
      );
      expect(calls.single.path, '/x/v3/fav/resource/copy');
      expect(calls.single.form['tar_media_id'], 33);
      expect(calls.single.form['resources'], '1001:24,1002:24');

      calls.clear();
      expect(
        await repo.removeTracksFromFavoriteFolder(
          tracks: <Track>[tracks.last],
          mediaId: 11,
        ),
        1,
      );
      expect(calls.single.path, '/x/v3/fav/resource/batch-del');
      expect(calls.single.form['resources'], '999:12');
    });

    test('favorite folder tracks keep raw resource type and survive JSON cache', () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: <String, dynamic>{
                  'code': 0,
                  'data': <String, dynamic>{
                    'medias': <dynamic>[
                      <String, dynamic>{
                        'id': 826723,
                        'type': 24,
                        'bvid': 'BV1AM4m1U7sw',
                        'title': '宝宝巴士儿歌3D版',
                        'duration': 179,
                        'upper': <String, dynamic>{'name': '宝宝巴士'},
                      },
                    ],
                    'has_more': false,
                    'page_info': <String, dynamic>{'total': 1},
                  },
                },
              ),
            );
          },
        ),
      );
      final repo = BiliMusicRepository(
        BiliApiService(dio, BiliCookieStore(SharedPreferencesAsync()),
            BiliWbiSigner(dio)),
      );
      final tracks = await repo.favoriteFolderTracks(4916109080);
      expect(tracks.single.favoriteType, 24);
      expect(Track.fromJson(tracks.single.toJson()).favoriteType, 24);
      expect(tracks.single.copyWith(favoriteType: null).favoriteType, isNull);
      expect(
        await repo.favoriteResourceRefs(tracks),
        <FavoriteResourceRef>[(id: 826723, type: 24)],
      );
    });
  });
}
