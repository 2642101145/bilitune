import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/downloads/downloads_page.dart';
import '../../features/discover/discover_page.dart';
import '../../features/library/hidden_folders_page.dart';
import '../../features/library/library_page.dart';
import '../../features/library/playlist_detail_page.dart';
import '../../features/search/search_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/shell/app_shell.dart';

/// Top-level navigation targets. Branch index == position in this list.
class NavDestination {
  const NavDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.route,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String route;
}

const List<NavDestination> navDestinations = <NavDestination>[
  NavDestination(
    label: '发现音乐',
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
    route: '/discover',
  ),
  NavDestination(
    label: '搜索',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
    route: '/search',
  ),
  NavDestination(
    label: '我的歌单',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music_rounded,
    route: '/library',
  ),
  NavDestination(
    label: '下载',
    icon: Icons.download_outlined,
    selectedIcon: Icons.download_rounded,
    route: '/downloads',
  ),
  NavDestination(
    label: '设置',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    route: '/settings',
  ),
];

/// Mobile bottom-tab branches (design doc §7.2): 发现 / 搜索 / 音乐库 / 我的.
/// "我的" reuses the settings branch as a profile hub.
const List<({String label, IconData icon, IconData selectedIcon, int branch})>
mobileTabs =
    <({String label, IconData icon, IconData selectedIcon, int branch})>[
      (
        label: '发现',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        branch: 0,
      ),
      (
        label: '搜索',
        icon: Icons.search_outlined,
        selectedIcon: Icons.search_rounded,
        branch: 1,
      ),
      (
        label: '歌单',
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music_rounded,
        branch: 2,
      ),
      (
        label: '我的',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        branch: 4,
      ),
    ];

/// go_router 17.2.3 的 `GoRouterDelegate.popRoute()` 在路由配置尚未建立
/// (`currentConfiguration.matches.isEmpty`) 时会对空列表调用 `.last`，抛
/// `Bad state: No element`。release 下这个未捕获异常会让 Flutter 停止绘制，
/// 表现就是黑屏。返回键落到这个窗口时直接放行给系统，不进 go_router。
class SafeBackButtonDispatcher extends RootBackButtonDispatcher {
  SafeBackButtonDispatcher(this.router);

  final GoRouter router;

  @override
  Future<bool> didPopRoute() async {
    try {
      if (router.routerDelegate.currentConfiguration.matches.isEmpty) {
        return false;
      }
      return await super.didPopRoute();
    } catch (error, stackTrace) {
      // Any go_router pop failure must never escape into the Flutter framework.
      // An uncaught error here stops painting and shows as a black screen in
      // release builds. Log it and let the system handle the back press.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'app_router.dart',
          context: ErrorDescription('SafeBackButtonDispatcher.didPopRoute'),
        ),
      );
      return false;
    }
  }
}

final GoRouter appRouter = GoRouter(
  initialLocation: '/discover',
  routes: <RouteBase>[
    // 恢复隐藏歌单是 push 出来的独立全屏页，自带 Scaffold，不放进 shell 分支。
    GoRoute(
      path: '/hidden-folders',
      builder: (_, _) => const HiddenFoldersPage(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) =>
          AppShell(navigationShell: navigationShell),
      branches: <StatefulShellBranch>[
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/discover', builder: (_, _) => const DiscoverPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/search', builder: (_, _) => const SearchPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/library',
              builder: (_, _) => const LibraryPage(),
              routes: [
                // 歌单详情留在本 branch 内，继承 shell 的 MiniPlayer + 底部 tabs。
                GoRoute(
                  path: 'playlist/:playlistId',
                  builder: (_, state) => PlaylistDetailPage(
                    playlistId: state.pathParameters['playlistId'] ?? 'recent',
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/downloads',
              builder: (_, _) => const DownloadsPage(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
          ],
        ),
      ],
    ),
  ],
);

final SafeBackButtonDispatcher safeBackButtonDispatcher =
    SafeBackButtonDispatcher(appRouter);
