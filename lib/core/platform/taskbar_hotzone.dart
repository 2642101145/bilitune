import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import '../diagnostics/runtime_diagnostics.dart';

/// 全屏状态下，鼠标碰到任务栏区域时临时把窗口收窄到工作区，
/// 让任务栏露出来；鼠标回到内容区后恢复全屏。
///
/// 仅 Windows 生效。纯 Dart 实现，不依赖原生插件改动。
class DesktopTaskbarPeek {
  DesktopTaskbarPeek({this.pollInterval = const Duration(milliseconds: 120)});

  final Duration pollInterval;

  Timer? _timer;
  Rect? _fullRect;
  Rect? _workRect;
  bool _revealed = false;
  bool _busy = false;
  bool _enabled = false;

  bool get isRevealed => _revealed;

  Future<void> start() async {
    if (!Platform.isWindows || _timer != null) return;
    try {
      final fullRect = await windowManager.getBounds();
      final displays = await ScreenRetriever.instance.getAllDisplays();
      if (displays.isEmpty) return;

      final center = fullRect.center;
      Display best = displays.first;
      var bestDistance = double.infinity;
      for (final display in displays) {
        final rect = Rect.fromLTWH(
          display.visiblePosition?.dx ?? 0,
          display.visiblePosition?.dy ?? 0,
          display.size.width,
          display.size.height,
        );
        final distance = (rect.center - center).distance;
        if (distance < bestDistance) {
          bestDistance = distance;
          best = display;
        }
      }

      final visiblePosition = best.visiblePosition;
      final visibleSize = best.visibleSize;
      if (visiblePosition == null || visibleSize == null) return;

      final workRect = Rect.fromLTWH(
        visiblePosition.dx,
        visiblePosition.dy,
        visibleSize.width,
        visibleSize.height,
      );
      // 工作区与整屏一致（任务栏自动隐藏 / 无任务栏）时无需接管。
      final workInsideFull =
          workRect.left >= fullRect.left - 1 &&
          workRect.top >= fullRect.top - 1 &&
          workRect.right <= fullRect.right + 1 &&
          workRect.bottom <= fullRect.bottom + 1;
      if (workRect == fullRect || !workInsideFull) return;

      _fullRect = fullRect;
      _workRect = workRect;
      _enabled = true;
      RuntimeDiagnostics.instance.event(
        'PEEK',
        'start full=${fullRect.width.toInt()}x${fullRect.height.toInt()} '
        'work=${workRect.width.toInt()}x${workRect.height.toInt()}',
      );
      _timer = Timer.periodic(pollInterval, (_) => unawaited(_tick()));
    } catch (_) {}
  }

  Future<void> _tick() async {
    if (_busy || !_enabled || _fullRect == null || _workRect == null) return;
    _busy = true;
    try {
      final fullRect = _fullRect!;
      final workRect = _workRect!;
      final cursor = await ScreenRetriever.instance.getCursorScreenPoint();

      final insideFull =
          cursor.dx >= fullRect.left - 2 &&
          cursor.dx <= fullRect.right + 2 &&
          cursor.dy >= fullRect.top - 2 &&
          cursor.dy <= fullRect.bottom + 2;
      final outsideWork =
          cursor.dx < workRect.left ||
          cursor.dx > workRect.right ||
          cursor.dy < workRect.top ||
          cursor.dy > workRect.bottom;
      final shouldReveal = insideFull && outsideWork;

      if (shouldReveal != _revealed) {
        final target = shouldReveal ? workRect : fullRect;
        RuntimeDiagnostics.instance.event(
          'PEEK',
          'setBounds reveal=$shouldReveal '
          'pos=${target.left.toInt()},${target.top.toInt()} '
          'size=${target.width.toInt()}x${target.height.toInt()}',
        );
        await windowManager.setBounds(target);
        _revealed = shouldReveal;
      }
    } catch (_) {
      // 探测失败不影响播放，下次 tick 再试。
    } finally {
      _busy = false;
    }
  }

  /// [restoreFull] 为 false 时只停止轮询，不还原窗口尺寸
  /// （调用方紧接着会退出全屏，由原生层还原窗口）。
  Future<void> stop({bool restoreFull = true}) async {
    _timer?.cancel();
    _timer = null;
    _enabled = false;
    if (!_revealed || !restoreFull) return;
    final fullRect = _fullRect;
    _revealed = false;
    if (fullRect == null) return;
    RuntimeDiagnostics.instance.event(
      'PEEK',
      'stop restoreFull size=${fullRect.width.toInt()}x'
      '${fullRect.height.toInt()}',
    );
    try {
      await windowManager.setBounds(fullRect);
    } catch (_) {}
  }
}
