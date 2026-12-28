import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 更新分发使用的仓库。集中定义，避免 API 地址与「关于」页链接不一致。
class GithubRepositoryConfig {
  static const owner = '2642101145';
  static const name = 'bilitune';
  static const apiBase = 'https://api.github.com/repos/$owner/$name';
  static const htmlUrl = 'https://github.com/$owner/$name';
  static const releasesUrl = '$htmlUrl/releases/latest';
  static const configPath = 'config/mirrors.json';
  static const configRawUrl =
      'https://raw.githubusercontent.com/$owner/$name/main/$configPath';
  static const configCdnUrl =
      'https://cdn.jsdelivr.net/gh/$owner/$name@main/$configPath';
}

/// GitHub 匿名 API 每小时仅 60 次，公司/家庭 NAT 共享出口 IP 时很容易
/// 触发 403 限流。把技术异常转成可操作的提示，不把 DioException 原文
/// 直接抛给用户。
String describeUpdateError(Object error) {
  if (error is DioException && error.response?.statusCode == 403) {
    return 'GitHub 接口访问过于频繁（每小时 60 次上限），请稍后再试，'
        '或点「打开下载页」手动下载。';
  }
  if (error is DioException) {
    final code = error.response?.statusCode;
    if (code != null) return '更新服务返回错误（$code），请稍后再试。';
    return '无法连接更新服务，请检查网络后重试。';
  }
  return '检查更新失败，请稍后重试。';
}

class GithubReleaseAsset {
  const GithubReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256,
  });

  final String name;
  final Uri downloadUrl;
  final int sizeBytes;

  /// GitHub API 的 digest 字段，形如 sha256:abcdef…，用于镜像下载后校验，
  /// 防止第三方代理替换安装包内容。
  final String? sha256;

  factory GithubReleaseAsset.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString().trim() ?? '';
    final url = json['browser_download_url']?.toString().trim() ?? '';
    if (name.isEmpty || url.isEmpty) {
      throw StateError('Invalid GitHub release asset payload.');
    }
    final digest = json['digest']?.toString().trim() ?? '';
    return GithubReleaseAsset(
      name: name,
      downloadUrl: Uri.parse(url),
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      sha256: digest.startsWith('sha256:')
          ? digest.substring('sha256:'.length).toLowerCase()
          : null,
    );
  }
}

@immutable
class MirrorSource {
  const MirrorSource({
    required this.id,
    required this.label,
    required this.prefix,
  });

  final String id;
  final String label;
  final String prefix;

  factory MirrorSource.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final prefix = json['prefix']?.toString().trim() ?? '';
    if (id.isEmpty) throw StateError('Invalid mirror source payload.');
    return MirrorSource(
      id: id,
      label: json['label']?.toString().trim() ?? id,
      prefix: prefix,
    );
  }

  Uri buildUrl(Uri original) {
    if (prefix.isEmpty) return original;
    return Uri.parse('$prefix$original');
  }
}

@immutable
class MirrorConfig {
  const MirrorConfig({required this.version, required this.sources});

  final int version;
  final List<MirrorSource> sources;

  factory MirrorConfig.fromJson(Map<String, dynamic> json) {
    final sourcesRaw = json['sources'];
    final sources = <MirrorSource>[];
    if (sourcesRaw is List) {
      for (final item in sourcesRaw.whereType<Map>()) {
        sources.add(MirrorSource.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    if (sources.isEmpty) throw StateError('No mirror sources configured.');
    return MirrorConfig(
      version: (json['version'] as num?)?.toInt() ?? 1,
      sources: List<MirrorSource>.unmodifiable(sources),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': version,
    'sources': sources
        .map(
          (source) => <String, dynamic>{
            'id': source.id,
            'label': source.label,
            'prefix': source.prefix,
          },
        )
        .toList(growable: false),
  };

  /// 无配置时的兜底：官方直连 + 实测可用的镜像。
  static const fallback = MirrorConfig(
    version: 1,
    sources: <MirrorSource>[
      MirrorSource(id: 'direct', label: '官方源', prefix: ''),
      MirrorSource(
        id: 'ghfast',
        label: 'ghfast 加速',
        prefix: 'https://ghfast.top/',
      ),
      MirrorSource(
        id: 'fastgit',
        label: 'fastgit 加速',
        prefix: 'https://fastgit.cc/',
      ),
      MirrorSource(
        id: 'kdns',
        label: 'kdns 加速',
        prefix: 'https://xsadwsd.kdns.fr/',
      ),
      MirrorSource(
        id: 'ghproxy',
        label: 'ghproxy 加速',
        prefix: 'https://ghproxy.net/',
      ),
    ],
  );
}

@immutable
class GithubReleaseInfo {
  const GithubReleaseInfo({
    required this.tagName,
    required this.name,
    required this.htmlUrl,
    required this.body,
    required this.assets,
    required this.publishedAt,
  });

  final String tagName;
  final String name;
  final Uri htmlUrl;
  final String body;
  final List<GithubReleaseAsset> assets;
  final DateTime? publishedAt;

  factory GithubReleaseInfo.fromJson(Map<String, dynamic> json) {
    final assetsRaw = json['assets'];
    final assets = <GithubReleaseAsset>[];
    if (assetsRaw is List) {
      for (final item in assetsRaw.whereType<Map>()) {
        assets.add(GithubReleaseAsset.fromJson(Map<String, dynamic>.from(item)));
      }
    }

    final htmlUrl = json['html_url']?.toString().trim() ?? '';
    final tagName = json['tag_name']?.toString().trim() ?? '';
    if (htmlUrl.isEmpty || tagName.isEmpty) {
      throw StateError('Invalid GitHub release payload.');
    }

    final publishedAtRaw = json['published_at']?.toString().trim();
    final rawName = json['name']?.toString().trim() ?? '';
    return GithubReleaseInfo(
      tagName: tagName,
      name: rawName.isEmpty ? tagName : rawName,
      htmlUrl: Uri.parse(htmlUrl),
      body: json['body']?.toString().trim() ?? '',
      assets: List<GithubReleaseAsset>.unmodifiable(assets),
      publishedAt: publishedAtRaw == null || publishedAtRaw.isEmpty
          ? null
          : DateTime.tryParse(publishedAtRaw),
    );
  }
}

class GithubUpdateService {
  GithubUpdateService(this._dio);

  static const _repositoryApiBase = GithubRepositoryConfig.apiBase;
  static const _updatesFolderName = 'BiliTune';
  static const _publicAndroidDownloadDir = '/storage/emulated/0/Download/BiliTune';

  final Dio _dio;

  /// 更新包落盘目录：Android 优先公开 Download/BiliTune（文件管理器可直接找到
  /// APK 手动安装，绕开部分车机/ROM 安装权限跳转失效）；不可写时依次回退到
  /// 外部私有目录与应用内部 cache 目录。
  Future<Directory> _updateDirectory() async {
    if (Platform.isAndroid) {
      File? probe;
      try {
        final publicDownload = Directory(_publicAndroidDownloadDir);
        if (!await publicDownload.exists()) {
          await publicDownload.create(recursive: true);
        }
        probe = File(_joinPath(publicDownload.path, '.bilitune_probe'));
        await probe.writeAsString('ok');
        await probe.delete();
        return publicDownload;
      } catch (_) {
        try {
          await probe?.delete();
        } catch (_) {}
      }
      try {
        final external = await getExternalStorageDirectory();
        if (external != null) {
          final dir = Directory(_joinPath(external.path, _updatesFolderName));
          if (!await dir.exists()) await dir.create(recursive: true);
          return dir;
        }
      } catch (_) {}
    }

    Directory base;
    try {
      base = await getTemporaryDirectory();
    } catch (_) {
      base = await getApplicationDocumentsDirectory();
    }
    final directory = Directory(_joinPath(base.path, _updatesFolderName));
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<String> fetchLatestVersionTag() async {
    final response = await _dio.getUri(
      Uri.parse('$_repositoryApiBase/tags?per_page=50'),
    );
    final data = response.data;
    if (data is! List) {
      throw StateError('Unexpected GitHub tags response.');
    }

    String? latestTag;
    ReleaseVersion? latestVersion;
    for (final item in data.whereType<Map>()) {
      final tag = item['name']?.toString().trim();
      if (tag == null || tag.isEmpty) continue;
      try {
        final version = ReleaseVersion.parse(tag);
        if (latestVersion == null || version.compareTo(latestVersion) > 0) {
          latestTag = tag;
          latestVersion = version;
        }
      } catch (_) {}
    }

    if (latestTag == null) {
      throw StateError('No version tag was found on GitHub.');
    }
    return latestTag;
  }

  /// 读取最新正式发布。直接走 /releases/latest，不依赖 tags 列表，
  /// 这样 fork 仓库里从上游带来的旧 tag 不会干扰更新检测。
  Future<GithubReleaseInfo> fetchLatestRelease() async {
    final response = await _dio.getUri(
      Uri.parse('$_repositoryApiBase/releases/latest'),
    );
    final data = response.data;
    if (data is! Map) {
      throw StateError('Unexpected GitHub response.');
    }
    return GithubReleaseInfo.fromJson(Map<String, dynamic>.from(data));
  }

  Future<GithubReleaseInfo> fetchReleaseByTag(String tag) async {
    final encodedTag = Uri.encodeComponent(tag);
    final response = await _dio.getUri(
      Uri.parse('$_repositoryApiBase/releases/tags/$encodedTag'),
    );
    final data = response.data;
    if (data is! Map) {
      throw StateError('Unexpected GitHub response.');
    }
    return GithubReleaseInfo.fromJson(Map<String, dynamic>.from(data));
  }

  GithubReleaseAsset? selectInstallerAsset(GithubReleaseInfo release) {
    final assets = release.assets;
    if (assets.isEmpty) return null;

    if (Platform.isAndroid) {
      for (final asset in assets) {
        final name = asset.name.toLowerCase();
        if (name.endsWith('.apk')) {
          return asset;
        }
      }
      return null;
    }

    if (Platform.isWindows) {
      GithubReleaseAsset? fallback;
      for (final asset in assets) {
        final name = asset.name.toLowerCase();
        if (name.endsWith('.msi')) {
          return asset;
        }
        if (name.endsWith('.exe')) {
          fallback ??= asset;
        }
        if ((name.contains('setup') || name.contains('installer')) &&
            (name.endsWith('.exe') || name.endsWith('.msi'))) {
          return asset;
        }
      }
      return fallback;
    }

    return assets.first;
  }

  /// 从仓库拉镜像配置：raw 优先，失败回退 jsDelivr CDN。
  /// 两个地址都不通时由调用方用 MirrorConfig.fallback 兜底。
  Future<MirrorConfig> fetchMirrorConfig() async {
    Object? lastError;
    for (final url in <String>[
      GithubRepositoryConfig.configRawUrl,
      GithubRepositoryConfig.configCdnUrl,
    ]) {
      try {
        final response = await _dio.getUri<String>(
          Uri.parse(url),
          options: Options(
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 8),
            headers: const <String, dynamic>{'Accept': 'text/plain'},
          ),
        );
        final data = response.data;
        if (data is! String || data.trim().isEmpty) {
          throw StateError('Empty mirror config.');
        }
        return MirrorConfig.fromJson(
          Map<String, dynamic>.from(jsonDecode(data) as Map),
        );
      } catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? StateError('Unable to fetch mirror config.');
  }

  /// 多源下载：按配置顺序逐个尝试，成功且校验通过才返回。
  /// 每个源独立超时；onProgress 的 received/total 是单源内的字节数。
  /// 任何源下载完成后若 sha256 与官方 digest 不符，丢弃文件并换下一个源。
  Future<File> downloadWithFallback(
    GithubReleaseAsset asset,
    MirrorConfig config, {
    void Function(int received, int total, String sourceLabel)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final directory = await _updateDirectory();

    Object? lastError;
    for (final source in config.sources) {
      final file = File(_joinPath(directory.path, asset.name));
      try {
        if (await file.exists()) await file.delete();
        final uri = source.buildUrl(asset.downloadUrl);
        await _dio.downloadUri(
          uri,
          file.path,
          cancelToken: cancelToken,
          onReceiveProgress: onProgress == null
              ? null
              : (received, total) =>
                  onProgress(received, total, source.label),
          options: Options(
            followRedirects: true,
            // 单源超时：慢源快速跳过，不拖住整个下载。
            receiveTimeout: const Duration(seconds: 20),
            sendTimeout: const Duration(seconds: 10),
          ),
        );
        if (asset.sha256 != null) {
          final digest = sha256.convert(await file.readAsBytes()).toString();
          if (digest.toLowerCase() != asset.sha256) {
            throw StateError(
              '校验失败：${source.label} 返回的文件与官方签名不一致',
            );
          }
        }
        return file;
      } catch (error) {
        // 用户取消：直接把 Dio 的取消异常抛给上层，不再尝试下一个源。
        if (cancelToken?.isCancelled ?? false) rethrow;
        lastError = error;
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
    }
    throw lastError ?? StateError('所有下载源均不可用');
  }

  Future<File> downloadInstallerAsset(
    GithubReleaseAsset asset, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final directory = await _updateDirectory();

    final file = File(_joinPath(directory.path, asset.name));
    if (await file.exists()) {
      await file.delete();
    }

    await _dio.downloadUri(
      asset.downloadUrl,
      file.path,
      onReceiveProgress: onProgress,
      cancelToken: cancelToken,
      options: Options(
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    return file;
  }
}

class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  factory ReleaseVersion.parse(String raw) {
    final normalized = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final base = normalized.split('+').first.split('-').first;
    final parts = base.split('.');
    if (parts.length < 3) {
      throw FormatException('Invalid version: $raw');
    }

    final major = int.parse(parts[0]);
    final minor = int.parse(parts[1]);
    final patch = int.parse(parts[2]);
    return ReleaseVersion(major, minor, patch);
  }

  @override
  int compareTo(ReleaseVersion other) {
    final majorDiff = major.compareTo(other.major);
    if (majorDiff != 0) return majorDiff;
    final minorDiff = minor.compareTo(other.minor);
    if (minorDiff != 0) return minorDiff;
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

bool isRemoteReleaseNewer({
  required String currentVersion,
  required String remoteTag,
}) {
  try {
    final current = ReleaseVersion.parse(currentVersion);
    final remote = ReleaseVersion.parse(remoteTag);
    return remote.compareTo(current) > 0;
  } catch (_) {
    return false;
  }
}

String _joinPath(String left, String right) {
  final separator = Platform.pathSeparator;
  return left.endsWith(separator) ? '$left$right' : '$left$separator$right';
}
