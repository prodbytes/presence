import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, listEquals;
import 'package:flutter/material.dart';

import 'l10n/l10n.dart';
import 'tab_memory.dart';

/// The top-level destinations, in the bottom navigation bar.
enum HomeTab {
  camera('Camera', Icons.videocam_outlined, Icons.videocam),
  monitoring('Monitoring', Icons.monitor_heart_outlined, Icons.monitor_heart),
  settings('Settings', Icons.settings_outlined, Icons.settings),

  /// Admins only, when Settings' switch shows it (on by default in DEV,
  /// whose anonymous user is a root); after the always-shown tabs, so they
  /// keep their index.
  log('Log', Icons.receipt_long_outlined, Icons.receipt_long),

  /// Signed-in admins only (not DEV: there are no accounts): members'
  /// feedback, and a link to rbacr for vouchers and maintenance mode
  /// (`AdminView`). Before
  /// Profile; with the Log tab hidden it moves up, so map a tab to
  /// its controller index through the shown tabs ([HomeTabs.indexOf]),
  /// never by [HomeTab.index] alone.
  admin(
    'Admin',
    Icons.admin_panel_settings_outlined,
    Icons.admin_panel_settings,
  ),

  /// Signed-in users with access, not DEV (there are no accounts): who's
  /// signed in, the profile's devices, sign-out and about (`AccountSheet`,
  /// as a page). Always last, as phone apps put "You"; its icon is the
  /// user's avatar when there is one.
  profile('Profile', Icons.person_outline, Icons.person);

  const HomeTab(this.label, this.icon, this.selectedIcon, {String? title})
    : title = title ?? label;

  /// The navigation bar's label: short, as six tabs share a phone's width.
  final String label;

  /// The app bar's name for the open tab: [label], unless it has a longer one.
  final String title;

  /// [label] in the language shown.
  String labelIn(AppLocalizations l) => switch (this) {
    HomeTab.camera => l.navCamera,
    HomeTab.monitoring => l.navMonitoring,
    HomeTab.settings => l.navSettings,
    HomeTab.log => l.navLog,
    HomeTab.admin => l.navAdmin,
    HomeTab.profile => l.navProfile,
  };

  /// [title] in the language shown.
  String titleIn(AppLocalizations l) => labelIn(l);

  /// Outlined, while another tab is open.
  final IconData icon;

  /// Filled, while this tab is open.
  final IconData selectedIcon;

  /// The tabs shown, in [HomeTab] order: the Log tab with [log], the Admin tab with [admin], the Profile tab with
  /// [profile], the others always.
  static List<HomeTab> shown({
    required bool log,
    required bool admin,
    bool profile = false,
  }) => [
    for (final tab in values)
      if (switch (tab) {
        HomeTab.log => log,
        HomeTab.admin => admin,
        HomeTab.profile => profile,
        _ => true,
      })
        tab,
  ];

  /// The tab the app opens on, with access: Events (monitoring) in a
  /// desktop browser, where the app is mostly watched; the camera on a
  /// phone or tablet (the Android and iOS apps, and a browser on one),
  /// which is mostly a camera.
  static HomeTab startFor({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    final mobile =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    return isWeb && !mobile ? HomeTab.monitoring : HomeTab.camera;
  }

  /// [startFor] where the app is running.
  static HomeTab get platformStart =>
      startFor(isWeb: kIsWeb, platform: defaultTargetPlatform);
}

/// The home screen's tabs: which show ([tabs]), the [controller] the
/// navigation bar and its pages share, and the tab to open once there's
/// access ([restore]): the one remembered across refreshes ([TabMemory]),
/// else the [start] tab.
class HomeTabs {
  HomeTabs({
    required this.vsync,
    required this.memory,
    required List<HomeTab> shown,
    required this.onChanged,
    this.start = HomeTab.camera,
  }) {
    controller = _newController(shown, HomeTab.camera);
    _restoreTab = HomeTab.values.asNameMap()[memory.read()] ?? start;
  }

  /// The tab opened with nothing remembered ([HomeTab.platformStart] in
  /// the app).
  final HomeTab start;

  final TickerProvider vsync;

  /// Where the open tab is remembered.
  final TabMemory memory;

  /// Called on every change of the controller (a tab picked).
  final VoidCallback onChanged;

  /// The controller for the [tabs]: what the navigation bar and its pages
  /// show.
  late TabController controller;

  /// The tabs [controller] was made for, in order, so the navigation bar and
  /// its pages always match the controller's length.
  late List<HomeTab> tabs;

  /// The tab to open (the one open before a refresh, else [start]), until
  /// it can show ([restore]).
  HomeTab? _restoreTab;

  /// The open tab.
  HomeTab get current => tabs[controller.index];

  /// [tab]'s index in the navigation bar, or -1 when it isn't shown.
  int indexOf(HomeTab tab) => tabs.indexOf(tab);

  /// Whether [tab] is shown.
  bool shows(HomeTab tab) => tabs.contains(tab);

  /// Switches to [tab] at once, if it's shown.
  void jumpTo(HomeTab tab) {
    final index = indexOf(tab);
    if (index >= 0) controller.index = index;
  }

  /// Slides to [tab], if it's shown.
  void animateTo(HomeTab tab) {
    final index = indexOf(tab);
    if (index >= 0) controller.animateTo(index);
  }

  /// A controller for [shown], open on [tab] (or the camera, if it isn't
  /// shown).
  TabController _newController(List<HomeTab> shown, HomeTab tab) {
    tabs = shown;
    return TabController(
      length: shown.length,
      initialIndex: shown.indexOf(tab).clamp(0, shown.length - 1),
      vsync: vsync,
    )..addListener(_onTab);
  }

  void _onTab() {
    if (!controller.indexIsChanging) memory.write(current.name);
    onChanged();
  }

  /// Shows [shown] (the Log and Admin tabs come and go with the roles and
  /// the Log switch), staying on the same tab or, if it goes, the nearest
  /// one before it. Returns whether the tabs changed.
  bool sync(List<HomeTab> shown) {
    if (listEquals(shown, tabs)) return false;
    final old = controller..removeListener(_onTab);
    final stay = tabs
        .take(old.index + 1)
        .lastWhere(shown.contains, orElse: () => HomeTab.camera);
    controller = _newController(shown, stay);
    // The pages let go of it in this frame's build.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return true;
  }

  /// Opens the tab remembered from before a refresh, or else the [start]
  /// tab, once [hasAccess] (access is known only once the roles load).
  void restore({required bool hasAccess}) {
    final tab = _restoreTab;
    if (tab == null || !hasAccess) return;
    _restoreTab = null;
    jumpTo(tab);
  }

  void dispose() {
    controller
      ..removeListener(_onTab)
      ..dispose();
  }
}
