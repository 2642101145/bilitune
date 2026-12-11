import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows 单实例锁：通过监听本地回环端口确保同一台机器只跑一个进程。
///
/// 锁对象必须被长期持有（通常存到全局变量），进程退出时 socket 会自动关闭。
/// 非 Windows 平台返回 null，不参与单实例判定。
class WindowsSingleInstance {
  WindowsSingleInstance._();

  /// 锁端口。选一个高位、和业务无关的端口，降低被其他程序占用的概率。
  static const int lockPort = 47621;

  static ServerSocket? _lock;

  /// 尝试抢锁。成功返回锁对象（调用方需持有），失败返回 null。
  ///
  /// [port] 仅供测试注入独立端口，生产路径使用默认 [lockPort]。
  static Future<ServerSocket?> acquire({int port = lockPort}) async {
    if (!Platform.isWindows) return null;
    // 已持有锁视为抢占失败：无论是本进程重入，还是已有进程占用端口。
    if (_lock != null) return null;

    try {
      _lock = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
        shared: false,
      );
      return _lock;
    } on SocketException {
      return null;
    }
  }

  /// 抢锁失败时调用：把已有实例的窗口还原并置前，让用户知道应用已在运行。
  static void focusRunningInstance() {
    if (!Platform.isWindows) return;
    final title = 'BiliTune'.toNativeUtf16(allocator: calloc);
    try {
      final result = FindWindow(null, PCWSTR(title));
      final hwnd = result.value;
      if (hwnd == HWND(nullptr) || result.error.isError) return;
      ShowWindow(hwnd, SW_RESTORE);
      SetForegroundWindow(hwnd);
    } finally {
      calloc.free(title);
    }
  }

  /// 仅供测试/重启时清理，正常业务不要调用。
  static Future<void> releaseForTest() async {
    await _lock?.close();
    _lock = null;
  }
}
