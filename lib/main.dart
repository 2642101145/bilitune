import 'dart:io' show Platform, exit;

import 'package:media_kit/media_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/diagnostics/runtime_diagnostics.dart';
import 'core/performance/performance_policy.dart';
import 'core/platform/device_profile.dart';
import 'core/platform/notification_permission.dart';
import 'core/platform/single_instance.dart';
import 'core/platform/system_media_controls.dart';
import 'core/platform/windows_hotkeys.dart';
import 'core/theme/app_colors.dart';
import 'data/local/app_local_store.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Windows 单实例：抢不到锁说明已有实例在运行，直接退出，避免抢占播放器/媒体控制。
  // 锁对象必须持有到进程结束，不能局部释放。
  if (Platform.isWindows &&
      await WindowsSingleInstance.acquire() == null) {
    WindowsSingleInstance.focusRunningInstance();
    exit(0);
  }

  if (Platform.isWindows) {
    await RuntimeDiagnostics.instance.start();
  }

  MediaKit.ensureInitialized();
  await SystemMediaControls.instance.initialize();
  await NotificationPermission.requestIfNeeded();
  final deviceProfile = await DeviceProfile.load();
  final defaultLowPerformance = deviceProfile.isLowEnd;
  final bootstrap = await _loadBootstrapState(
    defaultLowPerformance: defaultLowPerformance,
  );
  applyImageCachePolicy(
    bootstrap.playbackSettings?.lowPerformanceMode ?? defaultLowPerformance,
  );

  if (Platform.isWindows) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1280, 820),
      minimumSize: Size(960, 640),
      center: true,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'BiliTune',
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(
    ProviderScope(
      overrides: [
        themeModeBootstrapProvider.overrideWithValue(bootstrap.themeMode),
        themeAccentBootstrapProvider.overrideWithValue(bootstrap.themeAccent),
        playbackSettingsBootstrapProvider.overrideWithValue(
          bootstrap.playbackSettings,
        ),
        downloadSettingsBootstrapProvider.overrideWithValue(
          bootstrap.downloadSettings,
        ),
        playbackBootstrapProvider.overrideWithValue(bootstrap.playback),
        playbackResumeBootstrapProvider.overrideWithValue(
          bootstrap.playbackResume,
        ),
        windowsHotkeyBootstrapProvider.overrideWithValue(bootstrap.hotkeys),
      ],
      child: const BiliTuneApp(),
    ),
  );
}

Future<_BootstrapState> _loadBootstrapState({
  bool defaultLowPerformance = false,
}) async {
  try {
    final store = AppLocalStore(SharedPreferencesAsync());
    // 各项互不依赖，并行读取缩短冷启动；非 Windows 不读 Windows 热键。
    final results = await Future.wait<Object?>(<Future<Object?>>[
      store.readPlaybackSettings(),
      store.readDownloadSettings(),
      store.readPlaybackState(),
      if (Platform.isWindows)
        store.readWindowsHotkeys()
      else
        Future<Object?>.value(const <Map<String, dynamic>>[]),
      store.readThemeMode(),
      store.readThemeAccent(),
      store.readPlaybackResume(),
    ]);
    final playbackSettingsRaw = results[0] as Map<String, dynamic>?;
    final downloadSettingsRaw = results[1] as Map<String, dynamic>?;
    final playbackRaw = results[2] as Map<String, dynamic>?;
    final hotkeysRaw = results[3] as List<Map<String, dynamic>>;
    final themeModeRaw = results[4] as String?;
    final themeAccentRaw = results[5] as String?;
    final playbackResumeRaw = results[6] as Map<String, dynamic>?;
    return _BootstrapState(
      playbackSettings: playbackSettingsRaw == null
          ? PlaybackSettings(lowPerformanceMode: defaultLowPerformance)
          : PlaybackSettings.fromJson(
              playbackSettingsRaw,
              lowPerformanceDefault: defaultLowPerformance,
            ),
      downloadSettings: downloadSettingsRaw == null
          ? null
          : DownloadSettings.fromJson(downloadSettingsRaw),
      playback: playbackRaw == null ? null : PlaybackState.fromJson(playbackRaw),
      playbackResume: PlaybackResume.fromJson(playbackResumeRaw),
      hotkeys: _decodeWindowsHotkeys(hotkeysRaw),
      themeMode: decodeThemeMode(themeModeRaw),
      themeAccent: decodeThemeAccent(themeAccentRaw),
    );
  } catch (_) {
    return _BootstrapState(
      playbackSettings: PlaybackSettings(
        lowPerformanceMode: defaultLowPerformance,
      ),
    );
  }
}

List<WindowsHotkeyBinding> _decodeWindowsHotkeys(
  List<Map<String, dynamic>> raw,
) {
  return raw
      .map((item) {
        try {
          return WindowsHotkeyBinding.fromJson(item);
        } catch (_) {
          return null;
        }
      })
      .whereType<WindowsHotkeyBinding>()
      .where((binding) => binding.isSet)
      .toList(growable: false);
}

class _BootstrapState {
  const _BootstrapState({
    this.playbackSettings,
    this.downloadSettings,
    this.playback,
    this.playbackResume,
    this.hotkeys = const <WindowsHotkeyBinding>[],
    this.themeMode = ThemeMode.system,
    this.themeAccent = ThemeAccent.bilibili,
  });

  final PlaybackSettings? playbackSettings;
  final DownloadSettings? downloadSettings;
  final PlaybackState? playback;
  final PlaybackResume? playbackResume;
  final List<WindowsHotkeyBinding> hotkeys;
  final ThemeMode themeMode;
  final ThemeAccent themeAccent;
}
