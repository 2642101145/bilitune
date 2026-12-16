import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// 设备能力画像，用于低性能模式首次启动时的自动判定。
///
/// Android 侧通过 `com.wep56.bilitune/device` 通道读取
/// `ActivityManager.MemoryInfo.totalMem`、CPU 核心数与 SDK 版本；
/// 其他平台或通道不可用时回退到 Dart 能拿到的信息。
class DeviceProfile {
  const DeviceProfile({
    this.totalRamMb = 0,
    this.cores = 1,
    this.sdkInt = 0,
  });

  final int totalRamMb;
  final int cores;
  final int sdkInt;

  /// 低端设备判定：Android 上满足任一条件即命中——
  /// 物理内存 ≤ 2GB、CPU 核心 ≤ 4、或 Android 7.x 及更早（SDK < 26）。
  /// M3X（2GB / Android 7.1.1 / SDK 25）会命中。
  bool get isLowEnd {
    if (!Platform.isAndroid) return false;
    if (totalRamMb > 0 && totalRamMb <= 2048) return true;
    if (cores > 0 && cores <= 4) return true;
    return sdkInt > 0 && sdkInt < 26;
  }

  static Future<DeviceProfile> load() async {
    final fallbackCores = Platform.numberOfProcessors;
    if (!Platform.isAndroid) {
      return DeviceProfile(cores: fallbackCores);
    }
    try {
      const channel = MethodChannel('com.wep56.bilitune/device');
      final result = await channel.invokeMapMethod<String, dynamic>(
        'getDeviceProfile',
      );
      if (result == null) return DeviceProfile(cores: fallbackCores);
      return DeviceProfile(
        totalRamMb: (result['totalRamMb'] as num?)?.toInt() ?? 0,
        cores: (result['cores'] as num?)?.toInt() ?? fallbackCores,
        sdkInt: (result['sdkInt'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return DeviceProfile(cores: fallbackCores);
    }
  }
}
