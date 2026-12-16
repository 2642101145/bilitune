import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:path_provider/path_provider.dart';

/// 运行时诊断日志，用于定位 Windows 长时间运行后整窗黑屏的问题。
///
/// 主线程每 2 秒写一次心跳（含帧计数），并主动请求一帧，用来区分
/// “没有界面变化所以没有帧”和“帧调度已经停摆”。
/// 独立 Isolate 的 watchdog 在主日志超过 8 秒未更新时记录 MAIN_STALL，
/// 这样即使 UI 线程完全卡死，也能留下停摆发生的时间点。
///
/// 日志落在应用支持目录：
///   bilitune_diag.log      主线程心跳与埋点事件
///   bilitune_watchdog.log  watchdog 记录（独立 Isolate 写）
class RuntimeDiagnostics {
  RuntimeDiagnostics._();

  static final RuntimeDiagnostics instance = RuntimeDiagnostics._();

  static const int _maxBytes = 512 * 1024;
  static const Duration _heartbeatInterval = Duration(seconds: 2);
  static const int _stallThresholdSeconds = 8;

  File? _mainLog;
  File? _watchdogLog;
  // 这三个字段需要持有引用，防止 Timer / Isolate / ReceivePort 被回收。
  // ignore: unused_field
  Timer? _heartbeatTimer;
  // ignore: unused_field
  Future<Isolate>? _watchdog;
  ReceivePort? _watchdogPort;
  bool _started = false;
  bool _errorHooksInstalled = false;
  Future<void> _writeChain = Future<void>.value();

  int _frameCount = 0;
  int _lastHeartbeatFrameCount = 0;

  bool get isStarted => _started;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final dir = await getApplicationSupportDirectory();
      _mainLog = File(
        '${dir.path}${Platform.pathSeparator}bilitune_diag.log',
      );
      _watchdogLog = File(
        '${dir.path}${Platform.pathSeparator}bilitune_watchdog.log',
      );
      _rotateIfNeeded();
      _installErrorHooks();
      _write('BOOT pid=${pid.toString()}');
      _startWatchdog();
      SchedulerBinding.instance.addPersistentFrameCallback(_onFrame);
      _heartbeatTimer = Timer.periodic(
        _heartbeatInterval,
        (_) => _heartbeat(),
      );
    } catch (_) {
      // 诊断失败绝不能影响主流程。
    }
  }

  /// 记录一次关键事件。全平台可调用，但未启动时静默忽略。
  void event(String tag, String message) {
    _write('EVT $tag $message');
  }

  void _onFrame(Duration timestamp) {
    _frameCount++;
  }

  void _heartbeat() {
    final delta = _frameCount - _lastHeartbeatFrameCount;
    _lastHeartbeatFrameCount = _frameCount;
    _write('HB frames=$_frameCount delta=$delta');
    // 没有界面变化时 Flutter 不会主动出帧，这里定期请求一帧，
    // 使 delta 持续为 0 成为可判定的“帧调度停摆”信号。
    try {
      SchedulerBinding.instance.scheduleFrame();
    } catch (_) {}
  }

  void _write(String line) {
    final file = _mainLog;
    if (file == null) return;
    final timestamp = DateTime.now().toIso8601String();
    // 曲名可能含换行，必须先压成单行，否则日志会被拆成无时间戳残片。
    final safeLine = line.replaceAll(RegExp(r'[\r\n]+'), ' ');
    // 串行追加，避免并发 writeAsString 造成日志行互相覆盖或乱序。
    _writeChain = _writeChain.then(
      (_) => _appendSafely(file, '$timestamp ${_short(safeLine)}\n'),
    );
  }

  static String _short(Object? value) {
    final text = value.toString();
    if (text.length <= 300) return text;
    return text.substring(0, 300);
  }

  void _installErrorHooks() {
    if (_errorHooksInstalled) return;
    _errorHooksInstalled = true;

    final previousFlutter = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      _write(
        'ERROR flutter exception=${_short(details.exception)} '
        'library=${_short(details.library ?? '-')}',
      );
      final handler = previousFlutter;
      if (handler != null) {
        handler(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      _write('ERROR async type=${error.runtimeType} message=${_short(error)}');
      return previousPlatform?.call(error, stack) ?? false;
    };
  }

  static Future<void> _appendSafely(File file, String content) async {
    try {
      await file.writeAsString(
        content,
        mode: FileMode.append,
        flush: false,
      );
    } catch (_) {
      // 诊断写盘失败不影响主流程。
    }
  }

  void _rotateIfNeeded() {
    for (final file in <File?>[_mainLog, _watchdogLog]) {
      try {
        if (file != null && file.existsSync() && file.lengthSync() > _maxBytes) {
          file.renameSync('${file.path}.1');
        }
      } catch (_) {}
    }
  }

  void _startWatchdog() {
    final mainLog = _mainLog;
    final watchdogLog = _watchdogLog;
    if (mainLog == null || watchdogLog == null) return;
    _watchdogPort = ReceivePort();
    _watchdogPort?.listen((message) {
      if (message is String) _write('WATCHDOG $message');
    });
    _watchdog = Isolate.spawn(_watchdogEntry, <String, dynamic>{
      'replyTo': _watchdogPort?.sendPort,
      'mainLog': mainLog.path,
      'watchdogLog': watchdogLog.path,
    });
  }

  static Future<void> _watchdogEntry(Map<String, dynamic> args) async {
    final SendPort? replyTo = args['replyTo'] as SendPort?;
    final File mainLog = File(args['mainLog'] as String);
    final File watchdogLog = File(args['watchdogLog'] as String);

    Timer.periodic(const Duration(seconds: 2), (_) {
      try {
        if (!mainLog.existsSync()) return;
        final age = DateTime.now().difference(mainLog.statSync().modified);
        if (age.inSeconds >= _stallThresholdSeconds) {
          final line =
              '${DateTime.now().toIso8601String()} MAIN_STALL '
              'age=${age.inSeconds}s\n';
          unawaited(_appendSafely(watchdogLog, line));
          replyTo?.send('main log stalled for ${age.inSeconds}s');
        }
      } catch (_) {}
    });
  }
}
