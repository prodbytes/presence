import 'package:flutter/material.dart';

import '../about.dart';
import '../camera_feeds.dart' show describeAge;
import '../cloud/cloud_sync.dart';
import '../delete_device.dart';
import '../show_device.dart';
import '../device_events.dart';
import '../device_grab.dart';
import '../device_memory.dart';
import '../cloud/live_sync.dart';
import '../connectivity.dart';
import '../device_presence.dart';
import '../events.dart';
import '../identity/device_os.dart';
import '../l10n/l10n.dart';
import 'auth_service.dart';
import 'brand_buttons.dart';
import 'delete_account.dart';
import 'linked_accounts_sheet.dart';
import 'rbacr_client.dart';
import 'plan_notice.dart';
import 'payments_client.dart';
import 'store_billing.dart';
import 'streamer_command.dart';
import 'profile_client.dart';
import 'roles_service.dart';
import 'voucher_code.dart';

/// The app bar's account button: the user's avatar when signed in, a person
/// icon otherwise. Opens [AccountSheet].
class AccountButton extends StatelessWidget {
  const AccountButton({
    super.key,
    required this.auth,
    this.sync,
    this.roles,
    this.profiles,
    this.log,
    this.deviceId,
    this.showDevice,
    this.deleteDevice,
    this.deleteAccount,
    this.onJoined,
  });

  final AuthService auth;
  final CloudSync? sync;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  /// Deletes another of the profile's devices from the sheet's list.
  final DeleteDevice? deleteDevice;

  /// Deletes the signed-in account, from the sheet's last button.
  final DeleteAccount? deleteAccount;

  /// Shows or hides a device's events here, from the sheet's list.
  final ShowDevice? showDevice;

  /// With [profiles], the sheet offers Linked accounts.
  final RolesService? roles;
  final ProfileClient? profiles;

  /// The events the sheet's device list comes from, and this device's ID.
  final EventLog? log;
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final user = auth.user;
        return IconButton(
          key: const Key('account-button'),
          tooltip: user == null
              ? context.l10n.authSignIn
              : context.l10n.authSignedInAs(user.identity),
          icon: user == null
              ? const Icon(Icons.person)
              : UserAvatar(user: user, radius: 14),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            // Room to scroll a long device list.
            isScrollControlled: true,
            // A device's ID shows its events ([ShowDeviceEvents]).
            builder: (_) => ShowDeviceEvents.capture(
              context,
              AccountSheet(
                auth: auth,
                sync: sync,
                roles: roles,
                profiles: profiles,
                log: log,
                deviceId: deviceId,
                showDevice: showDevice,
                deleteDevice: deleteDevice,
                deleteAccount: deleteAccount,
                onJoined: onJoined,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The app bar's sign-in control while signed out: "Sign in with Google"
/// ([GoogleSignInButton]; Google's own button on web). On iOS, where Sign in with Apple sits
/// beside Google and two buttons don't fit a 320 dp app bar, one "Sign
/// in" button opens [SignInSheet] with both. Nothing while the launch
/// check runs; if sign-in isn't set up, a person icon whose sheet says so.
class SignInAction extends StatelessWidget {
  const SignInAction({super.key, required this.auth});

  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    if (auth.checking) return const SizedBox.shrink();
    if (!auth.available) return AccountButton(auth: auth);
    if (auth.appleAvailable) {
      return Center(
        child: FilledButton.icon(
          key: const Key('sign-in'),
          icon: const Icon(Icons.login, size: 18),
          label: Text(context.l10n.authSignIn),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => SignInSheet(auth: auth),
          ),
        ),
      );
    }
    return Center(
      child:
          auth.buildSignInButton() ??
          GoogleSignInButton(
            key: const Key('google-sign-in'),
            height: 40,
            text: context.l10n.authSignInWithGoogle,
            onPressed: auth.signIn,
          ),
    );
  }
}

/// The sign-in error to show, translated where the app knows what it
/// means ([AuthService.problem]); the provider's own errors as they are.
String? authErrorText(AuthService auth, AppLocalizations l10n) =>
    switch (auth.problem) {
      AuthProblem.refused => l10n.authSessionRefused,
      AuthProblem.noVerifiedEmail => l10n.authNoVerifiedEmail,
      AuthProblem.notConfigured => l10n.authProviderNotConfigured,
      AuthProblem.unreachable => l10n.authSessionUnreachable,
      AuthProblem.sessionEnded => l10n.authSessionEnded,
      null => auth.error,
    };

/// The ways to sign in: Google's button and, on iOS, Sign in with Apple
/// above it, with equal prominence (App Store guideline 4.8): both full
/// width, the same height and shape, each in its brand's style
/// ([AppleSignInButton], [GoogleSignInButton]). Elsewhere, Google's alone
/// (Google's own rendered button on web).
class SignInButtons extends StatelessWidget {
  const SignInButtons({super.key, required this.auth});

  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final google =
        auth.buildSignInButton() ??
        GoogleSignInButton(
          key: const Key('google-sign-in'),
          text: l10n.authSignInWithGoogle,
          onPressed: auth.signIn,
        );
    if (!auth.appleAvailable) return google;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppleSignInButton(
          key: const Key('apple-sign-in'),
          text: l10n.authSignInWithApple,
          onPressed: auth.signInWithApple,
        ),
        const SizedBox(height: 12),
        google,
      ],
    );
  }
}

/// The sign-in sheet the iOS app bar's "Sign in" opens: both ways to sign
/// in ([SignInButtons]) and the last error. Closes once signed in.
class SignInSheet extends StatefulWidget {
  const SignInSheet({super.key, required this.auth});

  final AuthService auth;

  @override
  State<SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends State<SignInSheet> {
  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_changed);
  }

  @override
  void dispose() {
    widget.auth.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (widget.auth.user != null) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = authErrorText(widget.auth, context.l10n);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          key: const Key('sign-in-sheet'),
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.authSignInToPresence,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              SignInButtons(auth: widget.auth),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Sign in with Google, or show who is signed in, their profile and its
/// devices, and offer sign-out; then what Presence is ([AboutParagraph]).
/// A bottom sheet from [AccountButton] (signed in without access), or the
/// Profile tab's page.
class AccountSheet extends StatelessWidget {
  const AccountSheet({
    super.key,
    required this.auth,
    this.sync,
    this.roles,
    this.profiles,
    this.payments,
    this.store,
    this.log,
    this.deviceId,
    this.showDevice,
    this.deleteDevice,
    this.deleteAccount,
    this.onJoined,
    this.grabs,
    this.grabDevice,
    this.grabDevices,
    this.openEvent,
    this.openLink,
    this.now,
  });

  /// The grabs asked of the devices in the list ([grabDevice]), for each
  /// one's spinner and the link to its event.
  final DeviceGrabs? grabs;

  /// Asks a device for a grab (each one's grab button in the list): a
  /// clip, here or on that device. None: no grab buttons.
  final ValueChanged<String>? grabDevice;

  /// Asks these devices for a grab at once (the button above the list:
  /// every device that can take one). None: no such button.
  final ValueChanged<List<String>>? grabDevices;

  /// Opens a grab's event in the events view (the link under a device
  /// whose grab arrived). None: no link.
  final ValueChanged<AppEvent>? openEvent;

  /// Deletes the signed-in account (its last button, after asking; see
  /// [DeleteAccountButton]). None: no button.
  final DeleteAccount? deleteAccount;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  /// Shows or hides a device's events here (each one's eye button in the
  /// list; [EventLog.hiddenDevices]). None: no eye buttons.
  final ShowDevice? showDevice;

  /// Deletes another of the profile's devices (each one's delete button in
  /// the list, after asking whether to keep its videos). None: no delete
  /// buttons.
  final DeleteDevice? deleteDevice;

  final AuthService auth;

  /// The time the devices' last events are counted from (tests); defaults
  /// to the clock.
  final DateTime Function()? now;

  /// Opens the about paragraph's link (tests); defaults to the browser.
  final LinkOpener? openLink;

  /// Cloud uploads, when configured: their status shows under the email.
  final CloudSync? sync;

  /// With both, a Linked accounts button (see [LinkedAccountsSheet]).
  final RolesService? roles;
  final ProfileClient? profiles;

  /// The Premium plans' Stripe links, for the plan box's upgrade buttons.
  final PaymentsService? payments;

  /// The App Store's or Google Play's subscriptions (iOS, Android), for
  /// the plan box instead of Stripe's.
  final StoreBilling? store;

  /// The events whose device IDs list the profile's devices (see
  /// [profileDevices]), and this device's ID, listed first.
  final EventLog? log;
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      // Cloud and live sync too: this device's dot shows its connectivity.
      listenable: Listenable.merge([
        auth,
        ?roles,
        ?log,
        ?sync,
        ?sync?.live,
        ?payments,
        ?store,
        ?grabs,
      ]),
      builder: (context, _) {
        final user = auth.user;
        final error = authErrorText(auth, context.l10n);
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              key: const Key('account-sheet'),
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!auth.available) ...[
                    Icon(
                      Icons.lock_outline,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      auth.unavailableReason ?? context.l10n.authUnavailable,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ] else if (user == null) ...[
                    Text(
                      context.l10n.authSignInToPresence,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    SignInButtons(auth: auth),
                  ] else ...[
                    UserAvatar(user: user, radius: 32),
                    const SizedBox(height: 12),
                    if (user.name case final name?)
                      Text(name, style: theme.textTheme.titleMedium),
                    Text(
                      user.email,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    // Live sync and the cloud backup show on the other pages
                    // (the Events tab, Setup), not here.
                    if (roles case final roles?) ...[
                      const SizedBox(height: 8),
                      AccountRoles(roles: roles),
                    ],
                    if (roles?.profile case final profile?) ...[
                      const SizedBox(height: 16),
                      // Pings the devices while the list shows, for their
                      // presence dots.
                      PresencePinger(
                        live: sync?.live,
                        builder: (_) => ProfileDevices(
                          devices: [
                            for (final d in profileDeviceDetails(
                              log?.events ?? const [],
                              profileId: profile,
                              thisDevice: deviceId,
                              listed: sync?.deviceSlots?.devices ?? const [],
                            ))
                              // Deleted keeping its videos: off the list.
                              if (!(log?.removedFromList(d.id, d.lastEvent) ??
                                  false))
                                d,
                          ],
                          thisDevice: deviceId,
                          leader: sync?.deviceSlots?.leader,
                          hidden: switch (log) {
                            final log? => hiddenDevices(
                              log,
                              profileId: profile,
                              thisDevice: deviceId,
                            ).toSet(),
                            null => const {},
                          },
                          now: now,
                          live: sync?.live,
                          thisPresence: switch (roles) {
                            final roles? => Connectivity.of(
                              roles,
                              sync,
                              l: context.l10n,
                            ).presence,
                            null => null,
                          },
                          shown: switch (log) {
                            final log? => (id) => !log.hiddenDevices.contains(
                              id,
                            ),
                            null => null,
                          },
                          onShow: showDevice,
                          grabOf: grabs?.of,
                          onGrab: grabDevice,
                          onGrabAll: grabDevices,
                          // A request reaches the others through sync.
                          grabOthers: sync != null,
                          onOpenGrab: openEvent,
                          onDelete: switch (deleteDevice) {
                            final delete? =>
                              (id) => deleteDeviceAfterConfirming(
                                context,
                                deviceId: id,
                                events: deviceEventCount(
                                  log?.events ?? const [],
                                  deviceId: id,
                                  profileId: profile,
                                ),
                                delete: delete,
                              ),
                            null => null,
                          },
                        ),
                      ),
                    ],
                    // Free, Premium or Pro, and what each gives, under the
                    // devices it limits; not in DEV, where nothing syncs. An
                    // admin is Pro (as the auth API makes it).
                    if (roles case final roles?
                        when roles.hasAccess &&
                            roles.mode != ExecutionMode.dev) ...[
                      // What the plan hides, in one quiet line under the
                      // list, with a discreet Upgrade link on the web.
                      HiddenDevicesLine(
                        plan: roles.plan,
                        pastLimit: switch ((sync?.deviceSlots, deviceId)) {
                          (final slots?, final device?) => !slots.shows(device),
                          _ => false,
                        },
                        hidden: switch ((log, roles.profile)) {
                          (final log?, final profile?) => hiddenDevices(
                            log,
                            profileId: profile,
                            thisDevice: deviceId,
                          ).length,
                          _ => 0,
                        },
                        email: auth.user?.email,
                        profileId: roles.profile,
                        links: payments?.links,
                        openLink: openLink,
                      ),
                      const SizedBox(height: 12),
                      PlanNotice(
                        plan: roles.plan,
                        email: auth.user?.email,
                        links: payments?.links,
                        store: store,
                        profileId: roles.profile,
                        onCheckAgain: roles.refresh,
                        openLink: openLink,
                      ),
                    ],
                    // A premium profile can stream from a Raspberry Pi: the
                    // command to paste on it, with a new device and its key.
                    if ((roles, profiles) case (final roles?, final profiles?)
                        when roles.hasAccess &&
                            roles.mode != ExecutionMode.dev &&
                            (roles.isPremium || roles.isAdmin))
                      if (roles.profile case final profile?) ...[
                        const SizedBox(height: 12),
                        StreamerCommand(
                          profileId: profile,
                          auth: auth,
                          profiles: profiles,
                        ),
                      ],
                    if ((roles, profiles) case (
                      final roles?,
                      final profiles?,
                    )) ...[
                      const SizedBox(height: 8),
                      LinkedAccountsButton(
                        auth: auth,
                        roles: roles,
                        profiles: profiles,
                        sync: sync,
                        onJoined: onJoined,
                      ),
                    ],
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('sign-out'),
                      icon: const Icon(Icons.logout),
                      label: Text(context.l10n.authSignOut),
                      // Close the sheet first (as a page of the tabs there's
                      // nothing to close): signing out swaps the whole app
                      // for the sign-in screen.
                      onPressed: () {
                        Navigator.of(context).maybePop();
                        auth.signOut();
                      },
                    ),
                    // Last, apart: deleting the account (or, for the
                    // profile's owner, the whole profile). Only once the
                    // auth API has answered with the account's profile.
                    if ((deleteAccount, profiles, roles?.profile) case (
                      final delete?,
                      final profiles?,
                      final profile?,
                    )) ...[
                      const SizedBox(height: 8),
                      DeleteAccountButton(
                        auth: auth,
                        profiles: profiles,
                        profile: profile,
                        delete: delete,
                        openLink: openLink,
                      ),
                    ],
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.error),
                    ),
                  ],
                  // The profile's ID, discreet, at the bottom: it's for
                  // support and copying, not for reading every time.
                  if (user != null && roles?.profile != null) ...[
                    const SizedBox(height: 16),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${context.l10n.authProfile} '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.baseline,
                            baseline: TextBaseline.alphabetic,
                            child: SelectableText(
                              roles!.profile!,
                              key: const Key('profile-id'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  AboutParagraph(openLink: openLink),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Every device ID in [events] of [profileId] (the profile's devices, synced
/// from its cloud folder), sorted, with [thisDevice] first even before it
/// has an event.
List<String> profileDevices(
  Iterable<AppEvent> events, {
  required String profileId,
  String? thisDevice,
  Iterable<String> listed = const [],
}) {
  final others = {
    for (final event in events)
      if (event.profileId == profileId) ?event.deviceId,
    ...listed,
  }..remove(thisDevice);
  return [?thisDevice, ...others.toList()..sort()];
}

/// [devices] with [thisDevice] first, then the most recently active: the
/// newer of a device's latest event and its latest answer over live sync
/// ([seenOf]). Devices never active come last; ties go by ID.
List<ProfileDevice> recentFirst(
  List<ProfileDevice> devices, {
  String? thisDevice,
  DateTime? Function(String device)? seenOf,
}) {
  DateTime? activeAt(ProfileDevice d) {
    final seen = seenOf?.call(d.id);
    final event = d.lastEvent;
    if (seen == null) return event;
    if (event == null) return seen;
    return seen.isAfter(event) ? seen : event;
  }

  final active = {for (final d in devices) d.id: activeAt(d)};
  int rank(ProfileDevice d) => d.id == thisDevice ? 0 : 1;
  int byActivity(ProfileDevice a, ProfileDevice b) {
    final (x, y) = (active[a.id], active[b.id]);
    if (x == null || y == null) return x == y ? 0 : (x == null ? 1 : -1);
    return y.compareTo(x);
  }

  return [...devices]..sort(
    (a, b) => switch (rank(a).compareTo(rank(b))) {
      0 => switch (byActivity(a, b)) {
        0 => a.id.compareTo(b.id),
        final c => c,
      },
      final c => c,
    },
  );
}

/// One of the profile's devices, as the account sheet lists it: its ID,
/// its operating system ([AppEvent.os] of its latest event that has one;
/// [DeviceOs.current] for this device when none does) and the time of its
/// latest event (null: none yet).
typedef ProfileDevice = ({
  String id,
  String? os,
  DateTime? lastEvent,
  int? memoryMb,
});

/// [profileDevices], each with its operating system and latest event (see
/// [ProfileDevice]). Events not saved yet, without a device ID, are
/// [thisDevice]'s. [listed] are the profile's devices as the auth API
/// lists them (`DeviceSlots.devices`): they show even before their first
/// event, such as a Raspberry Pi streamer that hasn't seen anyone yet.
List<ProfileDevice> profileDeviceDetails(
  Iterable<AppEvent> events, {
  required String profileId,
  String? thisDevice,
  Iterable<String> listed = const [],
}) {
  final latest = <String, DateTime>{};
  final os = <String, (DateTime, String)>{};
  final memory = <String, (DateTime, int)>{};
  for (final event in events) {
    if (event.profileId != profileId) continue;
    final device = EventTimeline.deviceOf(event, thisDevice);
    if (device == null) continue;
    final time = event.time;
    final seen = latest[device];
    if (seen == null || time.isAfter(seen)) latest[device] = time;
    final name = event.os;
    final named = os[device];
    if (name != null && (named == null || time.isAfter(named.$1))) {
      os[device] = (time, name);
    }
    final mb = event.memoryMb;
    final known = memory[device];
    if (mb != null && (known == null || time.isAfter(known.$1))) {
      memory[device] = (time, mb);
    }
  }
  return [
    for (final id in profileDevices(
      events,
      profileId: profileId,
      thisDevice: thisDevice,
      listed: listed,
    ))
      (
        id: id,
        os: os[id]?.$2 ?? (id == thisDevice ? DeviceOs.current : null),
        lastEvent: latest[id],
        memoryMb: memory[id]?.$2,
      ),
  ];
}

/// [time] to the second, as `2026-10-06 14:05:09`, in local time.
String exactTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  final t = time.toLocal();
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// The profile's devices, each with its operating system's
/// icon and name and how long ago its latest event was (the exact time in
/// a tooltip). IDs are selectable to copy; a tapped device ID shows its
/// events ([DeviceEventsLink]).
class ProfileDevices extends StatelessWidget {
  const ProfileDevices({
    super.key,
    required this.devices,
    this.thisDevice,
    this.now,
    this.shown,
    this.onShow,
    this.onDelete,
    this.grabOf,
    this.onGrab,
    this.onGrabAll,
    this.grabOthers = true,
    this.onOpenGrab,
    this.live,
    this.thisPresence,
    this.hidden = const {},
    this.leader,
  });

  /// The grab asked of a device ([DeviceGrabs.of]), if any: a spinner in
  /// place of its grab button while it's awaited, then a link to its event
  /// ([onOpenGrab]) or "No answer" under the device.
  final DeviceGrab? Function(String device)? grabOf;

  /// Asks a device for a grab (its grab button, before the eye). Every
  /// device that can take one has it, when set ([canGrab]).
  final ValueChanged<String>? onGrab;

  /// Asks every device that can take a grab ([canGrab]) for one, at once:
  /// the button above the list, beside the count, when set. Off while
  /// they're all being awaited.
  final ValueChanged<List<String>>? onGrabAll;

  /// Whether other devices than [thisDevice] can be asked (cloud sync
  /// carries the request).
  final bool grabOthers;

  /// Opens a grab's event in the events view.
  final ValueChanged<AppEvent>? onOpenGrab;

  /// Whether [device] can be asked for a grab: not a camera a streamer
  /// fetches clips from (it only has what the camera recorded), nor a
  /// streamer (a Linux device, as `BlinkSettings.streamersOf` tells them:
  /// it doesn't read requests), nor a device whose events are hidden here
  /// (the grab wouldn't show).
  bool canGrab(ProfileDevice device) =>
      (device.id == thisDevice || grabOthers) &&
      !AppEvent.fetchedCameraOs.contains(device.os) &&
      device.os != 'USB camera' &&
      (device.os != 'Linux' || device.id == thisDevice) &&
      !hidden.contains(device.id) &&
      (shown?.call(device.id) ?? true);

  /// The profile's leading streamer, labelled "leader": the one streamer
  /// that collects from the cameras that can't stream by themselves
  /// ([DeviceSlots.leader]).
  final String? leader;

  /// The devices whose events are hidden here (past the plan's limit),
  /// labelled "hidden".
  final Set<String> hidden;

  /// [thisDevice]'s presence dot, when given: its connectivity
  /// ([Connectivity.presence]), as the account sheet's indicator shows it.
  /// Otherwise green while live sync is connected.
  final DevicePresence? thisPresence;

  /// Live sync: which devices answer its pings, for each device's
  /// presence dot ([DevicePresence]).
  final LiveSync? live;

  final List<ProfileDevice> devices;

  /// Whether a device's events show here (its eye button's state);
  /// defaults to all.
  final bool Function(String device)? shown;

  /// Shows or hides a device's events here (its eye button, every
  /// device's, when set).
  final ShowDevice? onShow;

  /// Asks to delete a device (its delete button, beside the eye). Every
  /// device but [thisDevice] has one, when set: this device's next event
  /// would bring it back.
  final ValueChanged<String>? onDelete;

  /// Labelled "this device" in the list.
  final String? thisDevice;

  /// The time latest events are counted from; defaults to the clock.
  final DateTime Function()? now;

  /// A device ID's font size, before it's scaled down to fit its line.
  static const double deviceIdSize = 11;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    // A device's row is small (asked for: it was too big): its ID in
    // [deviceIdSize] (11 sp) on one line, its labels in bodySmall (12 sp),
    // its details in labelSmall (11 sp).
    final label = (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final small = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final at = (now ?? DateTime.now)();
    final available = liveAvailable(live);
    final l10n = context.l10n;
    final grabbable = [
      for (final d in devices)
        if (canGrab(d)) d.id,
    ];
    return Column(
      key: const Key('profile-devices'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l10n.authDeviceCount(devices.length), style: muted),
            ),
            if (onGrabAll case final onGrabAll? when grabbable.isNotEmpty)
              IconButton(
                key: const Key('profile-devices-grab-all'),
                tooltip: l10n.authGrabAll,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.grid_view, size: 20),
                onPressed:
                    grabbable.every(
                      (id) => grabOf?.call(id)?.state == DeviceGrabState.asking,
                    )
                    ? null
                    : () => onGrabAll(grabbable),
              ),
          ],
        ),
        for (final device in recentFirst(
          devices,
          thisDevice: thisDevice,
          seenOf: (id) => live?.seenOf(id),
        ))
          Row(
            key: Key('profile-device-${device.id}'),
            spacing: 8,
            children: [
              Tooltip(
                message: device.os ?? l10n.authOsUnknown,
                child: Icon(
                  DeviceOs.iconOf(device.os),
                  key: Key('profile-device-os-${device.id}'),
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The dot and the ID on one line, the ID scaled down
                    // to fit rather than broken mid-word; its labels
                    // ("this device", hidden) under it.
                    Row(
                      spacing: 8,
                      children: [
                        PresenceDot(
                          key: Key('presence-${device.id}'),
                          presence: switch (thisPresence) {
                            final presence? when device.id == thisDevice =>
                              presence,
                            _ => DevicePresence.of(
                              l: l10n,
                              answeredAt: live?.seenOf(device.id),
                              lastEvent: device.lastEvent,
                              now: at,
                              liveAvailable: available,
                              thisDevice: device.id == thisDevice,
                              connected: live?.showsLive ?? false,
                              timeout:
                                  live?.presenceTimeout ??
                                  DevicePresence.timeout,
                            ),
                          },
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: DeviceEventsLink(
                              device: device.id,
                              builder: (context, onTap) => SelectableText(
                                device.id,
                                key: Key('profile-device-id-${device.id}'),
                                onTap: onTap,
                                maxLines: 1,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: deviceIdSize,
                                  color: onTap == null
                                      ? null
                                      : theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (device.id == thisDevice ||
                        device.id == leader ||
                        hidden.contains(device.id))
                      Wrap(
                        spacing: 8,
                        children: [
                          if (device.id == thisDevice)
                            Text(l10n.authThisDevice, style: label),
                          if (device.id == leader)
                            Tooltip(
                              message: l10n.authLeaderTooltip,
                              child: Text(
                                l10n.authLeader,
                                key: Key('profile-device-leader-${device.id}'),
                                style: label.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          if (hidden.contains(device.id))
                            Tooltip(
                              message: l10n.authHiddenTooltip,
                              child: Text(
                                l10n.authHidden,
                                key: Key('profile-device-hidden-${device.id}'),
                                style: label.copyWith(
                                  color: theme.colorScheme.tertiary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    _withExactTime(
                      device.lastEvent,
                      Text.rich(
                        key: Key('profile-device-last-${device.id}'),
                        TextSpan(
                          children: [
                            if (device.os case final os?)
                              TextSpan(text: '$os · '),
                            if (device.memoryMb case final mb?)
                              TextSpan(text: '${formatMemory(mb)} · '),
                            TextSpan(
                              text: switch (device.lastEvent) {
                                null => l10n.authNoEvents,
                                final last => describeAge(
                                  at.difference(last),
                                  l10n,
                                ),
                              },
                            ),
                          ],
                        ),
                        style: small,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // The grab asked of it: a link to its event once it's
                    // here, or that the device didn't answer.
                    switch (grabOf?.call(device.id)) {
                      (state: DeviceGrabState.done, event: final event?)
                          when onOpenGrab != null =>
                        InkWell(
                          key: Key('profile-device-grab-open-${device.id}'),
                          onTap: () => onOpenGrab!(event),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              l10n.authGrabOpen,
                              style: label.copyWith(
                                color: theme.colorScheme.primary,
                                decoration: TextDecoration.underline,
                                decorationColor: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      (state: DeviceGrabState.unanswered, event: _) => Text(
                        l10n.authGrabUnanswered,
                        key: Key('profile-device-grab-unanswered-${device.id}'),
                        style: label.copyWith(
                          color: theme.colorScheme.tertiary,
                        ),
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ],
                ),
              ),
              if (onGrab case final onGrab? when canGrab(device))
                if (grabOf?.call(device.id)?.state == DeviceGrabState.asking)
                  Tooltip(
                    message: l10n.authGrabAsking,
                    child: SizedBox.square(
                      key: Key('profile-device-grabbing-${device.id}'),
                      dimension: 40,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else
                  IconButton(
                    key: Key('profile-device-grab-${device.id}'),
                    tooltip: l10n.authGrabDevice(device.id),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                    onPressed: () => onGrab(device.id),
                  ),
              if (onShow case final onShow?)
                if (shown?.call(device.id) ?? true)
                  IconButton(
                    key: Key('profile-device-hide-${device.id}'),
                    tooltip: l10n.authHideDevice(device.id),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.visibility_outlined, size: 20),
                    onPressed: () => onShow(device.id, false),
                  )
                else
                  IconButton(
                    key: Key('profile-device-show-${device.id}'),
                    tooltip: l10n.authShowDevice(device.id),
                    visualDensity: VisualDensity.compact,
                    color: theme.colorScheme.onSurfaceVariant,
                    icon: const Icon(Icons.visibility_off_outlined, size: 20),
                    onPressed: () => onShow(device.id, true),
                  ),
              if (onDelete case final onDelete? when device.id != thisDevice)
                IconButton(
                  key: Key('profile-device-delete-${device.id}'),
                  tooltip: l10n.authDeleteDevice(device.id),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => onDelete(device.id),
                ),
            ],
          ),
      ],
    );
  }

  /// [child] with the exact time of [last] in a tooltip, when there is one.
  /// The whole line carries it: a [WidgetSpan] around just the age would
  /// scale its text twice at a large system font size.
  static Widget _withExactTime(DateTime? last, Widget child) =>
      last == null ? child : Tooltip(message: exactTime(last), child: child);
}

/// Opens [LinkedAccountsSheet].
class LinkedAccountsButton extends StatelessWidget {
  const LinkedAccountsButton({
    super.key,
    required this.auth,
    required this.roles,
    required this.profiles,
    this.sync,
    this.label,
    this.onJoined,
  });

  final AuthService auth;
  final RolesService roles;
  final ProfileClient profiles;
  final CloudSync? sync;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  /// The button's text; "Linked accounts" by default.
  final String? label;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const Key('linked-accounts'),
    icon: const Icon(Icons.link),
    label: Text(label ?? context.l10n.authLinkedAccounts),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // Room for the keyboard under the code field.
      isScrollControlled: true,
      builder: (_) => LinkedAccountsSheet(
        auth: auth,
        roles: roles,
        profiles: profiles,
        sync: sync,
        onJoined: onJoined,
      ),
    ),
  );
}

/// The user's photo, or their initial when there's none (or it fails).
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, required this.radius});

  final AuthUser user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = user.label.characters.first.toUpperCase();
    final photo = user.photoUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      foregroundImage: photo == null ? null : NetworkImage(photo),
      onForegroundImageError: photo == null ? null : (_, _) {},
      child: Text(initial, style: TextStyle(fontSize: radius * 0.9)),
    );
  }
}

/// The signed-in user's roles, always shown under their email: a small
/// chip for their access, as rbacr's `presence` system gives it ([accessOf]:
/// Free Access, Premium Access, Pro Access or Admin Access, the rbacr role in its
/// tooltip), then one per other role ([labelOf]: Root, or the role's ID);
/// "No roles yet" without any, and "Checking roles…" while the auth API is
/// asked. The anonymous role isn't shown (it's everyone's before signing
/// in).
class AccountRoles extends StatelessWidget {
  const AccountRoles({super.key, required this.roles});

  final RolesService roles;

  /// The rbacr role (`free`, `premium`, `pro` or `admin`) that gave
  /// [held], the app's roles: the auth API turns `admin` into member,
  /// premium, pro and admin, `pro` into member, premium and pro, `premium`
  /// into member and premium, `free` into member. Null without membership.
  static String? accessOf(List<String> held) => held.contains(adminRole)
      ? 'admin'
      : held.contains(proRole)
      ? 'pro'
      : held.contains(premiumRole)
      ? 'premium'
      : held.contains(userRole)
      ? 'free'
      : null;

  /// What an rbacr [access] role is called here, in [l10n]'s language
  /// (English without).
  static String accessLabel(String access, [AppLocalizations? l10n]) {
    final l = l10n ?? lookupAppLocalizations(const Locale('en'));
    return switch (access) {
      'admin' => l.authAccessAdmin,
      'pro' => l.authAccessPro,
      'premium' => l.authAccessPremium,
      _ => l.authAccessFree,
    };
  }

  /// The roles [accessOf] stands for, which get no chip of their own.
  static const _accessRoles = {userRole, premiumRole, proRole, adminRole};

  /// What another role is called here, in [l10n]'s language (English
  /// without); an unknown one keeps its ID.
  static String labelOf(String role, [AppLocalizations? l10n]) =>
      switch (role) {
        rootRole =>
          (l10n ?? lookupAppLocalizations(const Locale('en'))).authRoleRoot,
        _ => role,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelMedium;
    final l10n = context.l10n;
    final access = accessOf(roles.roles);
    final others =
        [
          for (final role in roles.roles)
            if (role != anonymousRole && !_accessRoles.contains(role)) role,
        ]..sort((a, b) {
          // Root first, then the others by ID.
          final byRoot = (a == rootRole ? 0 : 1).compareTo(
            b == rootRole ? 0 : 1,
          );
          return byRoot != 0 ? byRoot : a.compareTo(b);
        });
    final shown = [
      if (access != null)
        (
          key: 'account-access',
          label: accessLabel(access, l10n),
          tip: 'rbacr: $access',
        ),
      for (final role in others)
        (key: 'account-role-$role', label: labelOf(role, l10n), tip: role),
    ];
    Widget note(String text) =>
        Text(text, style: style?.copyWith(color: scheme.onSurfaceVariant));
    return Semantics(
      container: true,
      label: shown.isEmpty
          ? null
          : l10n.authRolesSemantics(shown.map((chip) => chip.label).join(', ')),
      child: KeyedSubtree(
        key: const Key('account-roles'),
        child: switch (roles.state) {
          AccessState.starting || AccessState.checking when shown.isEmpty =>
            note(l10n.authCheckingRoles),
          _ when shown.isEmpty => note(l10n.authNoRoles),
          _ => Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in shown)
                Tooltip(
                  message: chip.tip,
                  excludeFromSemantics: true,
                  child: Container(
                    key: Key(chip.key),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ExcludeSemantics(
                      child: Text(chip.label, style: style),
                    ),
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }
}

/// Signed in without access: the sign-up icon. Its sheet lets the user
/// join free (iOS and Android) or subscribe at nu01.com (elsewhere), redeem
/// a voucher code, and check again.
class SignUpButton extends StatelessWidget {
  const SignUpButton({
    super.key,
    required this.auth,
    required this.roles,
    required this.rbacr,
    this.profiles,
    this.openLink,
    this.joinFree,
    this.onJoined,
  });

  final AuthService auth;
  final RolesService roles;
  final RbacrClient rbacr;
  final ProfileClient? profiles;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  /// Join free ([SignUpSheet.joinFree]); null where the sheet links to
  /// nu01.com instead.
  final Future<void> Function()? joinFree;

  /// Opens the subscription page; [launchLink] by default.
  final LinkOpener? openLink;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('sign-up'),
    tooltip: context.l10n.authSignUp,
    icon: const Icon(Icons.person_add_alt_1),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // Room for the keyboard under the voucher field.
      isScrollControlled: true,
      builder: (_) => SignUpSheet(
        auth: auth,
        roles: roles,
        rbacr: rbacr,
        profiles: profiles,
        openLink: openLink,
        joinFree: joinFree,
        onJoined: onJoined,
      ),
    ),
  );
}

/// What a signed-in user without access sees: join free in the app (iOS
/// and Android, where the stores' rules (App Store 3.1.1, Play's payments
/// policy) rule out sending users to subscribe on the web) or subscribe at
/// nu01.com (the web and desktop, where plans, Free and Premium, are
/// taken), redeem a voucher code, link an account that has access, or
/// check again.
class SignUpSheet extends StatefulWidget {
  const SignUpSheet({
    super.key,
    required this.auth,
    required this.roles,
    required this.rbacr,
    this.profiles,
    LinkOpener? openLink,
    this.joinFree,
    this.onJoined,
  }) : openLink = openLink ?? launchLink;

  final AuthService auth;
  final RolesService roles;
  final RbacrClient rbacr;

  /// When given, a member's other account can link to it instead.
  final ProfileClient? profiles;

  /// Opens the subscription page.
  final LinkOpener openLink;

  /// Join free: the payments API gives the account the free membership
  /// (`POST /api/payments/free`, [StoreBilling.joinFree]). Given on iOS and
  /// Android only: the sheet then offers Join free in nu01.com's place, and
  /// never mentions Premium's prices or subscribing on the web.
  final Future<void> Function()? joinFree;

  /// This device's side of joining a profile with the account's own data
  /// ([LinkedAccountsSheet.onJoined]).
  final JoinedProfile? onJoined;

  @override
  State<SignUpSheet> createState() => _SignUpSheetState();
}

/// How long after a redeemed code (or joining free) the roles are checked
/// once more.
const _redeemSettle = Duration(seconds: 2);

class _SignUpSheetState extends State<SignUpSheet> {
  final _code = TextEditingController();
  bool _redeeming = false;
  bool _joining = false;

  /// Joining free failed.
  bool _joinFailed = false;

  /// Join free, then re-asks the roles as a redeemed code does: at once,
  /// and once more [_redeemSettle] later while still without access.
  Future<void> _joinFree() async {
    final join = widget.joinFree;
    if (join == null || _joining) return;
    setState(() {
      _joining = true;
      _joinFailed = false;
    });
    try {
      await join();
      await widget.roles.refresh();
      if (!widget.roles.hasAccess) {
        await Future<void>.delayed(_redeemSettle);
        await widget.roles.refresh();
      }
    } catch (e) {
      debugPrint('Presence: joining free failed: $e');
      if (mounted) setState(() => _joinFailed = true);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// Why the code wasn't redeemed, in the language shown.
  String Function(AppLocalizations l10n)? _codeError;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  /// Redeems the voucher code with rbacr (`POST /api/vouchers/redeem`, as
  /// the user), then re-asks the roles: a valid code lets the user in at
  /// once. rbacr's role lookups may take about a second to see a new
  /// grant, so a check that comes back without access is made once more.
  Future<void> _redeem() async {
    final token = widget.auth.idToken;
    final code = _code.text.trim();
    if (token == null || code.isEmpty) return;
    setState(() {
      _redeeming = true;
      _codeError = null;
    });
    try {
      await widget.rbacr.redeem(token, code);
      if (mounted) _code.clear();
      await widget.roles.refresh();
      if (!widget.roles.hasAccess) {
        await Future<void>.delayed(_redeemSettle);
        await widget.roles.refresh();
      }
    } on RolesException catch (e) {
      if (mounted) {
        setState(
          () => _codeError = (l) => switch (e.statusCode) {
            402 when e is PaymentRequiredException && e.discount != null =>
              l.authVoucherDiscount(e.discount!),
            402 => l.authVoucherPayment,
            // rbacr: 404 an unknown code; 409 one that isn't active (not
            // started, expired, used up or disabled) or that this account
            // already redeemed.
            404 || 409 => l.authVoucherInvalid,
            429 => l.authVoucherTooMany,
            _ => l.authVoucherFailedDetail('$e'),
          },
        );
      }
    } catch (e) {
      if (mounted) setState(() => _codeError = (l) => l.authVoucherFailed);
    } finally {
      if (mounted) setState(() => _redeeming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final email = widget.auth.user?.email ?? l10n.authYourAccount;
    return ListenableBuilder(
      listenable: widget.roles,
      builder: (context, _) => SafeArea(
        child: Padding(
          key: const Key('sign-up-sheet'),
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(Icons.person_add_alt_1, size: 40, color: scheme.primary),
              if (widget.joinFree != null) ...[
                // iOS and Android: joining is in the app, never on the web.
                Text(l10n.authJoin, style: theme.textTheme.titleLarge),
                Text(
                  l10n.authJoinFreeText(email),
                  key: const Key('subscribe-text'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                _joining
                    ? const CircularProgressIndicator(key: Key('joining-free'))
                    : FilledButton.icon(
                        key: const Key('join-free'),
                        icon: const Icon(Icons.how_to_reg),
                        label: Text(l10n.authJoinFree),
                        onPressed: _joinFree,
                      ),
                if (_joinFailed)
                  Text(
                    l10n.authJoinFreeFailed,
                    key: const Key('join-free-error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error),
                  ),
              ] else ...[
                Text(l10n.authSubscribe, style: theme.textTheme.titleLarge),
                Text(
                  l10n.authSubscribeText(email),
                  key: const Key('subscribe-text'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                FilledButton.icon(
                  key: const Key('subscribe'),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(l10n.authSubscribeButton),
                  onPressed: () => openOrCopyLink(
                    context,
                    DeviceSlots.signUp,
                    widget.openLink,
                  ),
                ),
              ],
              const Divider(),
              Text(
                l10n.authVoucherPrompt,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('voucher-code'),
                      controller: _code,
                      enabled: !_redeeming,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: maxVoucherCode,
                      decoration: InputDecoration(
                        labelText: l10n.authVoucherLabel,
                        hintText: '2026Q4-OTTER-FALCON-LEMUR',
                        border: const OutlineInputBorder(),
                        counterText: '',
                      ),
                      onSubmitted: (_) => _redeem(),
                    ),
                  ),
                  _redeeming
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : FilledButton.tonal(
                          key: const Key('redeem-voucher'),
                          onPressed: _code.text.trim().isEmpty ? null : _redeem,
                          child: Text(l10n.authRedeem),
                        ),
                ],
              ),
              if (_codeError case final error?)
                Text(
                  error(l10n),
                  key: const Key('voucher-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error),
                ),
              if (widget.profiles case final profiles?)
                LinkedAccountsButton(
                  auth: widget.auth,
                  roles: widget.roles,
                  profiles: profiles,
                  label: l10n.authLinkOtherAccount,
                  onJoined: widget.onJoined,
                ),
              widget.roles.state == AccessState.checking
                  ? const CircularProgressIndicator()
                  : TextButton.icon(
                      key: const Key('check-access'),
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.authCheckAgain),
                      onPressed: widget.roles.refresh,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
