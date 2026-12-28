part of '../providers.dart';

@immutable
class WindowsStartupState {
  const WindowsStartupState({
    this.enabled = false,
    this.isLoading = false,
    this.errorMessage,
  });

  final bool enabled;
  final bool isLoading;
  final String? errorMessage;

  WindowsStartupState copyWith({
    bool? enabled,
    bool? isLoading,
    Object? errorMessage = _unset,
  }) {
    return WindowsStartupState(
      enabled: enabled ?? this.enabled,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

class WindowsStartupNotifier extends Notifier<WindowsStartupState> {
  bool _bootstrapped = false;

  @override
  WindowsStartupState build() {
    if (!Platform.isWindows) {
      return const WindowsStartupState(enabled: false, isLoading: false);
    }
    if (!_bootstrapped) {
      _bootstrapped = true;
      unawaited(Future<void>.microtask(_load));
    }
    return const WindowsStartupState(isLoading: true);
  }

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final enabled = await WindowsStartupManager.isEnabled();
      state = WindowsStartupState(enabled: enabled, isLoading: false);
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }

  Future<void> setEnabled(bool value) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await WindowsStartupManager.setEnabled(value);
      state = WindowsStartupState(enabled: value, isLoading: false);
    } catch (error) {
      state = state.copyWith(isLoading: false, errorMessage: error.toString());
    }
  }
}

final windowsStartupProvider =
    NotifierProvider<WindowsStartupNotifier, WindowsStartupState>(
      WindowsStartupNotifier.new,
    );

final playbackBootstrapProvider = Provider<PlaybackState?>((ref) => null);

final windowsHotkeyBootstrapProvider = Provider<List<WindowsHotkeyBinding>>(
  (ref) => const <WindowsHotkeyBinding>[],
);

class WindowsHotkeyNotifier extends Notifier<List<WindowsHotkeyBinding>> {
  bool _hydrated = false;

  @override
  List<WindowsHotkeyBinding> build() {
    if (!_hydrated) {
      _hydrated = true;
      unawaited(_load());
    }
    return ref.read(windowsHotkeyBootstrapProvider);
  }

  Future<void> setBinding(WindowsHotkeyBinding binding) async {
    if (!binding.isSet) {
      await clearBinding(binding.action);
      return;
    }

    final next = <WindowsHotkeyBinding>[
      for (final existing in state)
        if (existing.action != binding.action &&
            existing.signature != binding.signature)
          existing,
      binding,
    ];
    state = next;
    await _persist(next);
  }

  Future<void> clearBinding(WindowsHotkeyAction action) async {
    final next = state
        .where((binding) => binding.action != action)
        .toList(growable: false);
    state = next;
    await _persist(next);
  }

  Future<void> clearAll() async {
    state = const <WindowsHotkeyBinding>[];
    await _persist(state);
  }

  Future<void> _persist(List<WindowsHotkeyBinding> bindings) {
    return ref
        .read(appLocalStoreProvider)
        .saveWindowsHotkeys(
          bindings.map((binding) => binding.toJson()).toList(growable: false),
        );
  }

  Future<void> _load() async {
    try {
      final bindings = await ref
          .read(appLocalStoreProvider)
          .readWindowsHotkeys();
      final parsed = bindings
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
      if (state.isEmpty && parsed.isNotEmpty) {
        state = parsed;
      }
    } catch (_) {}
  }
}

final windowsHotkeysProvider =
    NotifierProvider<WindowsHotkeyNotifier, List<WindowsHotkeyBinding>>(
      WindowsHotkeyNotifier.new,
    );

@immutable
class AppUpdateState {
  const AppUpdateState({
    this.isChecking = false,
    this.latestRelease,
    this.hasUpdate,
    this.errorMessage,
    this.isDownloading = false,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.downloadedPath,
    this.downloadError,
    this.downloadSource,
  });

  final bool isChecking;
  final GithubReleaseInfo? latestRelease;
  final bool? hasUpdate;
  final String? errorMessage;
  final bool isDownloading;
  final int receivedBytes;
  final int totalBytes;
  final String? downloadedPath;
  final String? downloadError;
  final String? downloadSource;

  /// 0~1；总量未知时返回 -1 交给 UI 显示不确定进度。
  double get downloadProgress {
    if (totalBytes <= 0) return -1;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  String get label {
    if (isDownloading) {
      final progress = downloadProgress;
      if (progress < 0) return '下载中...';
      return '下载中 ${(progress * 100).round()}%';
    }
    if (downloadedPath != null) return '已下载，点此安装';
    if (isChecking) return '检查中...';
    if (errorMessage != null) return '检查失败';
    if (latestRelease == null) return '手动检查';
    return hasUpdate == true ? '有更新' : '已是最新';
  }

  AppUpdateState copyWith({
    bool? isChecking,
    Object? latestRelease = _unset,
    Object? hasUpdate = _unset,
    Object? errorMessage = _unset,
    bool? isDownloading,
    int? receivedBytes,
    int? totalBytes,
    Object? downloadedPath = _unset,
    Object? downloadError = _unset,
    Object? downloadSource = _unset,
  }) {
    return AppUpdateState(
      isChecking: isChecking ?? this.isChecking,
      latestRelease: identical(latestRelease, _unset)
          ? this.latestRelease
          : latestRelease as GithubReleaseInfo?,
      hasUpdate: identical(hasUpdate, _unset)
          ? this.hasUpdate
          : hasUpdate as bool?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      isDownloading: isDownloading ?? this.isDownloading,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedPath: identical(downloadedPath, _unset)
          ? this.downloadedPath
          : downloadedPath as String?,
      downloadError: identical(downloadError, _unset)
          ? this.downloadError
          : downloadError as String?,
      downloadSource: identical(downloadSource, _unset)
          ? this.downloadSource
          : downloadSource as String?,
    );
  }
}

@immutable
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestRelease,
    required this.hasUpdate,
    required this.installerAsset,
  });

  final PackageInfo currentVersion;
  final GithubReleaseInfo latestRelease;
  final bool hasUpdate;
  final GithubReleaseAsset? installerAsset;
}

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  Future<UpdateCheckResult?> checkForUpdate() async {
    if (state.isChecking) return null;
    state = state.copyWith(isChecking: true, errorMessage: null);
    try {
      final packageInfo = await ref.read(packageInfoProvider.future);
      final updateService = ref.read(githubUpdateServiceProvider);
      final release = await updateService.fetchLatestRelease();
      final hasUpdate = isRemoteReleaseNewer(
        currentVersion: packageInfo.version,
        remoteTag: release.tagName,
      );
      final installerAsset = updateService.selectInstallerAsset(release);
      state = AppUpdateState(
        isChecking: false,
        latestRelease: release,
        hasUpdate: hasUpdate,
      );
      return UpdateCheckResult(
        currentVersion: packageInfo,
        latestRelease: release,
        hasUpdate: hasUpdate,
        installerAsset: installerAsset,
      );
    } catch (error) {
      state = state.copyWith(
        isChecking: false,
        errorMessage: describeUpdateError(error),
      );
      return null;
    }
  }

  Future<File> downloadInstaller(GithubReleaseInfo release) async {
    final asset = ref
        .read(githubUpdateServiceProvider)
        .selectInstallerAsset(release);
    if (asset == null) {
      throw StateError('当前版本没有可用的安装包。');
    }
    return ref.read(githubUpdateServiceProvider).downloadInstallerAsset(asset);
  }

  /// 后台下载：立即返回，进度写入 state 供 UI 监听。
  /// 重复调用会取消上一次未完成的下载，避免两个下载写同一个文件互相覆盖。
  Future<void> startBackgroundDownload(GithubReleaseInfo release) async {
    final asset = ref
        .read(githubUpdateServiceProvider)
        .selectInstallerAsset(release);
    if (asset == null) {
      state = state.copyWith(downloadError: '当前版本没有可用的安装包。');
      return;
    }

    // Android 9 及以下写公开 Download 目录需要存储权限；拒绝则自动回退私有目录。
    await AppInstaller.ensureExternalDownloadAccess();

    _downloadCancelToken?.cancel();
    final cancelToken = CancelToken();
    _downloadCancelToken = cancelToken;
    _lastDownloadCancelled = false;

    // 先用缓存配置立即开跑，同时后台刷新；下次下载用上最新镜像列表。
    final config = await _loadMirrorConfig();
    unawaited(_refreshMirrorConfig());

    state = state.copyWith(
      isDownloading: true,
      receivedBytes: 0,
      totalBytes: asset.sizeBytes,
      downloadedPath: null,
      downloadError: null,
      downloadSource: null,
    );
    try {
      final file = await ref.read(githubUpdateServiceProvider)
          .downloadWithFallback(
            asset,
            config,
            cancelToken: cancelToken,
            onProgress: (received, total, sourceLabel) {
              if (cancelToken.isCancelled) return;
              state = state.copyWith(
                receivedBytes: received,
                totalBytes: total > 0 ? total : asset.sizeBytes,
                downloadSource: sourceLabel,
              );
            },
          );
      if (cancelToken.isCancelled) return;
      state = state.copyWith(
        isDownloading: false,
        receivedBytes: state.totalBytes,
        downloadedPath: file.path,
        downloadError: null,
      );
    } catch (error) {
      if (cancelToken.isCancelled) return;
      state = state.copyWith(
        isDownloading: false,
        downloadError: '下载失败：$error',
      );
    } finally {
      if (identical(_downloadCancelToken, cancelToken)) {
        _downloadCancelToken = null;
      }
    }
  }

  void cancelDownload() {
    _downloadCancelToken?.cancel();
    _downloadCancelToken = null;
    _lastDownloadCancelled = true;
    state = state.copyWith(isDownloading: false);
  }

  /// 供前台下载流程区分「用户取消」与「真实失败」，避免误报失败 toast。
  bool get lastDownloadCancelled => _lastDownloadCancelled;

  /// 缓存优先：网络不通或 API 限流时用上次的镜像列表，再退回内置兜底。
  Future<MirrorConfig> _loadMirrorConfig() async {
    try {
      final raw = await ref.read(appLocalStoreProvider).readMirrorConfig();
      if (raw != null && raw.isNotEmpty) {
        return MirrorConfig.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      }
    } catch (_) {}
    return MirrorConfig.fallback;
  }

  Future<void> _refreshMirrorConfig() async {
    try {
      final config = await ref
          .read(githubUpdateServiceProvider)
          .fetchMirrorConfig();
      await ref
          .read(appLocalStoreProvider)
          .saveMirrorConfig(jsonEncode(config.toJson()));
    } catch (_) {
      // 配置拉取失败不影响下载：用缓存或内置兜底继续。
    }
  }

  CancelToken? _downloadCancelToken;
  bool _lastDownloadCancelled = false;

  Future<bool> canInstallApk() => AppInstaller.canInstallApk();

  Future<void> openInstallSettings() => AppInstaller.openInstallSettings();

  Future<bool> launchInstaller(String path) =>
      AppInstaller.launchInstaller(path);
}

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);

class SidebarCollapsedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final sidebarCollapsedProvider =
    NotifierProvider<SidebarCollapsedNotifier, bool>(
      SidebarCollapsedNotifier.new,
    );

class NowPlayingOpenNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final nowPlayingOpenProvider = NotifierProvider<NowPlayingOpenNotifier, bool>(
  NowPlayingOpenNotifier.new,
);
