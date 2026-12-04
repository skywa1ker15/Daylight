import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:daylight/core/services/auth_service.dart';
import 'package:daylight/core/services/entitlement_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

final _now = DateTime.utc(2026, 6, 15, 12);

Entitlement _e(EntitlementStatus s, {Duration? expiresIn}) =>
    Entitlement(status: s, productId: 'daylight_plus', expiryDate: expiresIn == null ? null : _now.add(expiresIn));

const _hash = 'a3f1c2d4e5b6a7980f1e2d3c4b5a69780f1e2d3c4b5a69780f1e2d3c4b5a6978';

void main() {
  group('Entitlement.isPremiumAt (status × expiry)', () {
    const future = Duration(days: 3);
    const past = Duration(seconds: -1);

    test('active / grace / canceled with future expiry → premium', () {
      expect(_e(EntitlementStatus.active, expiresIn: future).isPremiumAt(_now), isTrue);
      expect(_e(EntitlementStatus.inGracePeriod, expiresIn: future).isPremiumAt(_now), isTrue);
      expect(_e(EntitlementStatus.canceled, expiresIn: future).isPremiumAt(_now), isTrue);
    });

    test('granting statuses with past or missing expiry → not premium', () {
      for (final s in [EntitlementStatus.active, EntitlementStatus.inGracePeriod, EntitlementStatus.canceled]) {
        expect(_e(s, expiresIn: past).isPremiumAt(_now), isFalse, reason: '$s past');
        expect(_e(s).isPremiumAt(_now), isFalse, reason: '$s no expiry');
      }
    });

    test('expired, revoked, on hold, paused, pending, none → never premium', () {
      for (final s in [
        EntitlementStatus.expired,
        EntitlementStatus.revoked,
        EntitlementStatus.onHold,
        EntitlementStatus.paused,
        EntitlementStatus.pending,
        EntitlementStatus.none,
      ]) {
        expect(_e(s, expiresIn: future).isPremiumAt(_now), isFalse, reason: '$s');
      }
    });

    test('clock-based expiry: premium until the instant, not after', () {
      final e = _e(EntitlementStatus.active, expiresIn: const Duration(hours: 1));
      expect(e.isPremiumAt(_now.add(const Duration(minutes: 59))), isTrue);
      expect(e.isPremiumAt(_now.add(const Duration(hours: 1))), isFalse);
      expect(e.isPremiumAt(_now.add(const Duration(hours: 2))), isFalse);
    });

    test('guest / free entitlement → not premium', () {
      expect(Entitlement.free.isPremiumAt(_now), isFalse);
    });
  });

  group('ServerEntitlement.fromData', () {
    test('parses Timestamp, millis and DateTime dates', () {
      final ms = _now.add(const Duration(days: 30)).millisecondsSinceEpoch;
      final a = ServerEntitlement.fromData({
        'status': 'active',
        'productId': 'daylight_plus',
        'expiryDate': Timestamp.fromMillisecondsSinceEpoch(ms),
        'lastVerifiedAt': ms - 1000,
        'purchaseTokenHash': _hash,
      });
      expect(a.entitlement.status, EntitlementStatus.active);
      expect(a.entitlement.expiryDate!.millisecondsSinceEpoch, ms);
      expect(a.entitlement.lastVerifiedAt!.millisecondsSinceEpoch, ms - 1000);
      expect(a.purchaseTokenHash, _hash);
      final b = ServerEntitlement.fromData({'status': 'inGracePeriod', 'expiryDate': DateTime.utc(2030)});
      expect(b.entitlement.expiryDate, DateTime.utc(2030));
    });

    test('unknown or missing status never grants premium', () {
      final e = ServerEntitlement.fromData({'status': 'superActive', 'expiryDate': DateTime.utc(2100)}).entitlement;
      expect(e.status, EntitlementStatus.none);
      expect(e.isPremiumAt(_now), isFalse);
      expect(ServerEntitlement.fromData(const {}).entitlement.isPremiumAt(_now), isFalse);
    });
  });

  group('FirestoreEntitlementService', () {
    late FakeAuthService auth;
    late FakeEntitlementRemoteSource remote;
    late FakeEntitlementCache cache;
    late FirestoreEntitlementService service;
    late List<Entitlement> seen;
    late StreamSubscription<Entitlement> sub;

    const user = AuthUser(uid: 'u1', providerIds: ['password']);
    final activeData = {
      'status': 'active',
      'productId': 'daylight_plus',
      'expiryDate': DateTime.utc(2100),
      'lastVerifiedAt': DateTime.utc(2026),
      'purchaseTokenHash': _hash,
    };

    Future<void> pump() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    setUp(() {
      auth = FakeAuthService();
      remote = FakeEntitlementRemoteSource();
      cache = FakeEntitlementCache();
      service = FirestoreEntitlementService(authState: auth.authState, remote: remote, cache: cache);
      seen = [];
      sub = service.watch().listen(seen.add);
    });

    tearDown(() => sub.cancel());

    test('guest → free', () async {
      await pump();
      expect(seen, [Entitlement.free]);
    });

    test('server snapshot grants premium and is mirrored to the cache', () async {
      auth.setUser(user);
      await pump();
      remote.controllerFor('u1').add(RemoteEntitlementSnapshot(data: activeData, fromCache: false));
      await pump();
      expect(seen.last.status, EntitlementStatus.active);
      expect(seen.last.isPremiumAt(_now), isTrue);
      expect(cache.values['u1']!.status, EntitlementStatus.active);
    });

    test('offline start uses the cached entitlement; a cache-served missing doc is ignored', () async {
      cache.values['u1'] = Entitlement(status: EntitlementStatus.active, expiryDate: DateTime.utc(2100));
      auth.setUser(user);
      await pump();
      expect(seen.last.status, EntitlementStatus.active);
      remote.controllerFor('u1').add(const RemoteEntitlementSnapshot(data: null, fromCache: true));
      await pump();
      expect(seen.last.status, EntitlementStatus.active, reason: 'offline cache miss says nothing');
      expect(cache.values.containsKey('u1'), isTrue);
    });

    test('cached entitlement only grants premium until its expiry', () async {
      cache.values['u1'] = Entitlement(status: EntitlementStatus.active, expiryDate: _now.add(const Duration(hours: 1)));
      auth.setUser(user);
      await pump();
      expect(seen.last.isPremiumAt(_now), isTrue);
      expect(seen.last.isPremiumAt(_now.add(const Duration(hours: 2))), isFalse);
    });

    test('server says no document → free and cache cleared', () async {
      cache.values['u1'] = Entitlement(status: EntitlementStatus.active, expiryDate: DateTime.utc(2100));
      auth.setUser(user);
      await pump();
      remote.controllerFor('u1').add(const RemoteEntitlementSnapshot(data: null, fromCache: false));
      await pump();
      expect(seen.last, Entitlement.free);
      expect(cache.values.containsKey('u1'), isFalse);
    });

    test('revocation from the server removes premium', () async {
      auth.setUser(user);
      await pump();
      final c = remote.controllerFor('u1');
      c.add(RemoteEntitlementSnapshot(data: activeData, fromCache: false));
      await pump();
      c.add(RemoteEntitlementSnapshot(data: {...activeData, 'status': 'revoked'}, fromCache: false));
      await pump();
      expect(seen.last.status, EntitlementStatus.revoked);
      expect(seen.last.isPremiumAt(_now), isFalse);
      expect(cache.values['u1']!.status, EntitlementStatus.revoked);
    });

    test('remote errors keep the last value', () async {
      cache.values['u1'] = Entitlement(status: EntitlementStatus.inGracePeriod, expiryDate: DateTime.utc(2100));
      auth.setUser(user);
      await pump();
      remote.controllerFor('u1').addError(Exception('offline'));
      await pump();
      expect(seen.last.status, EntitlementStatus.inGracePeriod);
    });

    test('sign-out → free', () async {
      auth.setUser(user);
      await pump();
      remote.controllerFor('u1').add(RemoteEntitlementSnapshot(data: activeData, fromCache: false));
      await pump();
      auth.setUser(null);
      await pump();
      expect(seen.last, Entitlement.free);
    });
  });
}
