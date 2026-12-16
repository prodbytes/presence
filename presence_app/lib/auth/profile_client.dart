import 'dart:convert';

import 'package:http/http.dart' as http;

import 'roles_service.dart';

/// One Google account of the signed-in user's profile.
class ProfileAccount {
  const ProfileAccount({
    required this.email,
    required this.owner,
    required this.current,
  });

  factory ProfileAccount.fromJson(Map<String, Object?> json) => ProfileAccount(
    email: '${json['email'] ?? ''}',
    owner: json['owner'] == true,
    current: json['current'] == true,
  );

  final String email;

  /// Made the profile: its roles are the profile's, and it can't be unlinked.
  final bool owner;

  /// The account signed in now.
  final bool current;
}

/// What becomes of the signed-in account's own cloud data (its profile's
/// folder: events, clips, recordings) when it joins another profile with a
/// link code.
enum LinkData {
  /// Moved into the profile it joins, which then has both accounts'.
  merge,

  /// Deleted, in the cloud and on this device, before it joins.
  prune,
}

/// Runs once the signed-in account joined profile [to] from [from] (its
/// profile before; null: unknown) with its own cloud data as [data]: this
/// device's events of [from] become [to]'s (merge) or are deleted (prune)
/// (`_joinedProfile` in main.dart).
typedef JoinedProfile = Future<void> Function(
  String? from,
  String to,
  LinkData data,
);

/// A link refused because the account has cloud data of its own (409,
/// `"reason": "ownData"`): [ProfileClient.join] links it, saying what
/// becomes of that data.
class LinkHasOwnData extends RolesException {
  LinkHasOwnData({required this.events, this.more = false}) : super(409);

  /// How many events its cloud folder holds ([more]: at least that many).
  final int events;
  final bool more;
}

/// A join of another profile the auth API started and hasn't finished:
/// the account's own folder is still being moved or deleted.
class PendingJoin {
  const PendingJoin({required this.profile, required this.data});

  /// The profile it joins.
  final String profile;
  final LinkData data;
}

/// `GET /api/auth/profile`: the signed-in account's profile and accounts.
class ProfileListing {
  const ProfileListing({this.profile, this.accounts = const [], this.joining});

  final String? profile;

  /// The owner first.
  final List<ProfileAccount> accounts;

  /// A join this account started and hasn't finished; null: none.
  final PendingJoin? joining;
}

/// What [ProfileClient.join] did.
class ProfileJoin {
  const ProfileJoin({
    this.profile,
    this.accounts = const [],
    this.complete = true,
  });

  /// The profile the account is in now: the one it joined, once [complete].
  final String? profile;
  final List<ProfileAccount> accounts;

  /// False while the account's folder is still being moved or deleted: it's
  /// still in its own profile; ask again ([ProfileListing.joining]).
  final bool complete;
}

/// A one-time code that links another account to this profile.
class LinkCode {
  const LinkCode({required this.code, required this.expiresAt});

  /// As shown and typed: `ABCD-EFGH`.
  final String code;
  final DateTime expiresAt;
}

/// A device's stream key, as the auth API made it: shown once.
class StreamKey {
  const StreamKey({
    required this.profile,
    required this.device,
    required this.key,
  });

  final String profile;
  final String device;

  /// `psk_…`: only its hash is kept.
  final String key;
}

/// What `POST /api/auth/account/delete` deleted.
class AccountDeletion {
  const AccountDeletion({
    required this.profile,
    this.wholeProfile = false,
    this.accounts = 0,
    this.objects = 0,
    this.complete = true,
  });

  factory AccountDeletion.fromJson(Map<String, Object?> json) =>
      AccountDeletion(
        profile: json['profile'] is String ? json['profile']! as String : null,
        wholeProfile: json['deleted'] == 'profile',
        accounts: (json['accounts'] as num?)?.toInt() ?? 0,
        objects: (json['objects'] as num?)?.toInt() ?? 0,
        complete: json['complete'] != false,
      );

  /// The profile it was (null: the account had none left, nothing to do).
  final String? profile;

  /// The owner's: the whole profile went, with every account linked to it.
  /// Otherwise only this account left the profile.
  final bool wholeProfile;

  /// How many accounts lost the profile (this one included).
  final int accounts;

  /// How many files of the profile's cloud folder went in this request.
  final int objects;

  /// False while the profile's folder isn't empty yet: ask again.
  final bool complete;
}

/// The auth API's profile routes: a profile is one person's cloud folder,
/// whichever of their Google accounts signs in. Failures throw
/// [RolesException] with the HTTP status (404: a wrong, used or expired
/// code; 409: the account can't be linked or unlinked, [LinkHasOwnData]
/// when it has cloud data of its own; 429: throttled).
abstract class ProfileClient {
  /// The profile's accounts, the owner first.
  Future<List<ProfileAccount>> accounts(String idToken);

  /// The profile, its accounts and a join of another not finished yet.
  Future<ProfileListing> listing(String idToken);

  /// A new code another account can use, for 10 minutes.
  Future<LinkCode> linkCode(String idToken);

  /// Moves the signed-in account into the profile of [code]; its accounts.
  /// Throws [LinkHasOwnData] when the account has cloud data of its own:
  /// then [join].
  Future<List<ProfileAccount>> link(String idToken, String code);

  /// Moves the signed-in account into the profile of [code] with its own
  /// cloud data as [data]: merged into that profile's, or pruned. Asks
  /// again while the API says it isn't done (a big folder), up to [rounds]
  /// times. A join already started carries on, whatever [code] is.
  Future<ProfileJoin> join(
    String idToken,
    String code,
    LinkData data, {
    int rounds = 30,
  });

  /// Removes [email] from the profile; the accounts left.
  Future<List<ProfileAccount>> unlink(String idToken, String email);

  /// A new stream key for [device], a device of the profile to be (a
  /// Raspberry Pi running the streamer), replacing any key it had
  /// (`POST /api/auth/profile/stream-key`).
  Future<StreamKey> streamKey(String idToken, String device);

  /// Deletes the signed-in account (`POST /api/auth/account/delete`) of
  /// [profile], the profile the app shows (409 if it's another now): a
  /// linked account leaves the profile; its owner deletes the whole
  /// profile, its cloud data and every linked account's link. Asks again
  /// while the API says it isn't [AccountDeletion.complete] (a big folder),
  /// up to [rounds] times.
  Future<AccountDeletion> deleteAccount(
    String idToken,
    String profile, {
    int rounds = 20,
  });
}

/// The real client, next to `GET /api/auth` (see [HttpRolesClient]).
class HttpProfileClient implements ProfileClient {
  HttpProfileClient(this.base, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri base;
  final http.Client _client;

  Future<Map<String, Object?>> _send(
    String method,
    String path,
    String idToken, [
    String body = '',
  ]) async {
    final request = http.Request(method, base.resolve(path))
      ..headers['authorization'] = 'Bearer $idToken';
    if (method == 'POST') {
      request.headers['content-type'] = 'text/plain; charset=utf-8';
      request.bodyBytes = utf8.encode(body);
    }
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode == 409) {
      final refusal = _json(response.body);
      if (refusal['reason'] == 'ownData') {
        throw LinkHasOwnData(
          events: (refusal['events'] as num?)?.toInt() ?? 0,
          more: refusal['more'] == true,
        );
      }
    }
    if (response.statusCode ~/ 100 != 2) {
      throw RolesException(response.statusCode);
    }
    return (jsonDecode(response.body) as Map).cast<String, Object?>();
  }

  static Map<String, Object?> _json(String body) {
    try {
      final json = jsonDecode(body);
      return json is Map ? json.cast<String, Object?>() : const {};
    } on FormatException {
      return const {};
    }
  }

  static List<ProfileAccount> _accounts(Map<String, Object?> body) {
    final accounts = body['accounts'];
    return accounts is List
        ? [
            for (final a in accounts)
              if (a is Map) ProfileAccount.fromJson(a.cast<String, Object?>()),
          ]
        : const [];
  }

  @override
  Future<List<ProfileAccount>> accounts(String idToken) async =>
      (await listing(idToken)).accounts;

  @override
  Future<ProfileListing> listing(String idToken) async {
    final body = await _send('GET', '/api/auth/profile', idToken);
    final joining = body['joining'];
    return ProfileListing(
      profile: body['profile'] is String ? body['profile']! as String : null,
      accounts: _accounts(body),
      joining: joining is Map
          ? _pending(joining.cast<String, Object?>())
          : null,
    );
  }

  static PendingJoin? _pending(Map<String, Object?> json) {
    final data = LinkData.values.where((d) => d.name == json['data']);
    return json['profile'] is String && data.isNotEmpty
        ? PendingJoin(profile: json['profile']! as String, data: data.first)
        : null;
  }

  @override
  Future<ProfileJoin> join(
    String idToken,
    String code,
    LinkData data, {
    int rounds = 30,
  }) async {
    for (var round = 0; ; round++) {
      final body = await _send(
        'POST',
        '/api/auth/profile/link?data=${data.name}',
        idToken,
        code,
      );
      if (body['complete'] != false) {
        return ProfileJoin(
          profile: body['profile'] is String
              ? body['profile']! as String
              : null,
          accounts: _accounts(body),
        );
      }
      if (round + 1 >= rounds) return const ProfileJoin(complete: false);
    }
  }

  @override
  Future<LinkCode> linkCode(String idToken) async {
    final body = await _send('POST', '/api/auth/profile/link-code', idToken);
    return LinkCode(
      code: '${body['code']}',
      expiresAt:
          DateTime.tryParse('${body['expiresAt']}') ??
          DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<List<ProfileAccount>> link(String idToken, String code) async =>
      _accounts(await _send('POST', '/api/auth/profile/link', idToken, code));

  @override
  Future<StreamKey> streamKey(String idToken, String device) async {
    final body = await _send(
      'POST',
      '/api/auth/profile/stream-key',
      idToken,
      device,
    );
    return StreamKey(
      profile: '${body['profile']}',
      device: '${body['device']}',
      key: '${body['key']}',
    );
  }

  @override
  Future<AccountDeletion> deleteAccount(
    String idToken,
    String profile, {
    int rounds = 20,
  }) async {
    var objects = 0;
    for (var round = 0; ; round++) {
      final result = AccountDeletion.fromJson(
        await _send('POST', '/api/auth/account/delete', idToken, profile),
      );
      objects += result.objects;
      if (result.complete || round + 1 >= rounds) {
        return AccountDeletion(
          profile: result.profile,
          wholeProfile: result.wholeProfile,
          accounts: result.accounts,
          objects: objects,
          complete: result.complete,
        );
      }
    }
  }

  @override
  Future<List<ProfileAccount>> unlink(String idToken, String email) async =>
      _accounts(
        await _send('POST', '/api/auth/profile/unlink', idToken, email),
      );
}
