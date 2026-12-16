import 'package:flutter/material.dart';

import '../auth/account_sheet.dart';
import '../auth/auth_service.dart';
import '../auth/delete_account.dart';
import '../auth/rbacr_client.dart';
import '../auth/profile_client.dart';
import '../auth/roles_service.dart';
import '../cloud/cloud_sync.dart';
import '../delete_device.dart';
import '../show_device.dart';
import '../events.dart';
import '../home_tabs.dart';
import '../l10n/l10n.dart';
import 'dev_mode_label.dart';

/// The home screen's app bar: on the left the open screen's name, bold
/// (over the camera, the mode menu instead: [modeMenu]), and the "dev"
/// label in DEV; on the right, only
/// without access: sign-in (signed out), or sign-up and the account button
/// (signed in without a role). The tabs, the Profile tab among them, are in
/// the bottom navigation bar ([HomeNavigationBar]). Clear over the camera, with a scrim
/// keeping the buttons readable.
class HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HomeAppBar({
    super.key,
    required this.tabs,
    required this.onCamera,
    required this.dev,
    required this.hasAccess,
    required this.signedIn,
    required this.auth,
    required this.roles,
    required this.rbacr,
    required this.profiles,
    required this.log,
    this.sync,
    this.deviceId,
    this.showDevice,
    this.deleteDevice,
    this.deleteAccount,
    this.onJoined,
    this.onHelp,
    this.modeMenu,
    this.joinFree,
  });

  /// Join free in the sign-up sheet (iOS and Android: the store billing's);
  /// null elsewhere, where the sheet links to nu01.com.
  final Future<void> Function()? joinFree;

  /// The Camera tab's mode menu ([CameraModeMenu]), in the title's place
  /// over the camera. None: no menu.
  final Widget? modeMenu;

  /// Opens Help (feedback and the team's answers): a button at the top
  /// right of Setup and Profile, not a tab, to save the navigation bar's
  /// room. None: no button.
  final VoidCallback? onHelp;

  final HomeTabs tabs;
  final bool onCamera;
  final bool dev;
  final bool hasAccess;
  final bool signedIn;
  final AuthService auth;
  final RolesService roles;
  final RbacrClient rbacr;
  final ProfileClient profiles;
  final EventLog log;
  final CloudSync? sync;
  final String? deviceId;
  final ShowDevice? showDevice;

  /// Deletes another of the profile's devices, from the account sheet's
  /// device list.
  final DeleteDevice? deleteDevice;

  /// Deletes the signed-in account, from the account sheet's last button.
  final DeleteAccount? deleteAccount;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppBar(
      // The screen's name (over the camera, the mode menu), then the "dev"
      // label in DEV.
      titleSpacing: 16,
      title: Row(
        children: [
          if (hasAccess && !onCamera) ...[
            // Shrinks rather than overflow (longer languages, phones).
            Flexible(
              child: Text(
                tabs.current.titleIn(context.l10n),
                key: const Key('screen-title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (dev) const SizedBox(width: 12),
          ],
          if (onCamera && modeMenu != null) ...[
            Flexible(child: modeMenu!),
            if (dev) const SizedBox(width: 12),
          ],
          if (dev) const Flexible(child: DevModeLabel()),
        ],
      ),
      backgroundColor: onCamera ? Colors.transparent : scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      // Over the camera, a scrim keeps the buttons readable.
      flexibleSpace: onCamera
          ? const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xB3000000), Color(0x00000000)],
                ),
              ),
            )
          : null,
      actions: [
        if (!hasAccess && !signedIn) ...[
          SignInAction(auth: auth),
          const SizedBox(width: 12),
        ] else if (!hasAccess) ...[
          // Signed in without a role: only their account, and sign-up.
          if (roles.state == AccessState.checking)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox.square(
                key: Key('checking-access'),
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            SignUpButton(
              auth: auth,
              roles: roles,
              rbacr: rbacr,
              profiles: profiles,
              joinFree: joinFree,
              onJoined: onJoined,
            ),
          AccountButton(
            auth: auth,
            roles: roles,
            profiles: profiles,
            log: log,
            deviceId: deviceId,
            showDevice: showDevice,
            deleteDevice: deleteDevice,
            deleteAccount: deleteAccount,
            onJoined: onJoined,
          ),
          const SizedBox(width: 4),
        ],
        // With access, the account is the navigation bar's Profile tab.
        if (hasAccess &&
            onHelp != null &&
            (tabs.current == HomeTab.settings ||
                tabs.current == HomeTab.profile)) ...[
          IconButton(
            key: const Key('help-button'),
            tooltip: context.l10n.navHelpTitle,
            icon: const Icon(Icons.help_outline),
            onPressed: onHelp,
          ),
          const SizedBox(width: 4),
        ],
      ],
    );
  }
}
