import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../shared/models/entitlement.dart';
import '../../shared/repositories/subscription_cache_repository.dart';
import 'app_logger.dart';
import 'auth_service.dart';

export '../../shared/models/entitlement.dart';

/// A server-written entitlement document (`entitlements/{uid}`) parsed.
class ServerEntitlement {
  const ServerEntitlement({required this.entitlement, this.purchaseTokenHash});

  final Entitlement entitlement;

  /// SHA-256 hex of the purchase token (as written by the backend).
  final String? purchaseTokenHash;

  /// Parses the document data written by the Cloud Functions. Accepts
  /// `DateTime`, Firestore `Timestamp` or epoch-millisecond numbers for dates.
  /// Unknown statuses map to [EntitlementStatus.none] (never premium).
  static ServerEntitlement fromData(Map<String, Object?> data) {
    final hash = data['purchaseTokenHash'];
    return ServerEntitlement(
      entitlement: Entitlement(
        status: EntitlementStatus.fromName(data['status'] as String?),
        productId: data['productId'] is String ? data['productId']! as String : null,
        expiryDate: _date(data['expiryDate']),
        lastVerifiedAt: _date(data['lastVerifiedAt']),
      ),
      purchaseTokenHash: hash is String ? hash : null,
    );
  }

  static DateTime? _date(Object? v) => switch (v) {
        DateTime d => d.toUtc(),
        Timestamp t => t.toDate().toUtc(),
        num n => DateTime.fromMillisecondsSinceEpoch(n.toInt(), isUtc: true),
        _ => null,
      };
}

/// One observation of the remote entitlement document.
class RemoteEntitlementSnapshot {
  const RemoteEntitlementSnapshot({required this.data, required this.fromCache});

  /// Null when the document doesn't exist.
  final Map<String, Object?>? data;

  /// True when served from Firestore's local cache (possibly stale/offline).
  final bool fromCache;
}

/// Source of truth: `entitlements/{uid}` (written only by Cloud Functions).
abstract interface class EntitlementRemoteSource {
  Stream<RemoteEntitlementSnapshot> watch(String uid);
}

class FirestoreEntitlementRemoteSource implements EntitlementRemoteSource {
  FirestoreEntitlementRemoteSource([FirebaseFirestore? firestore]) : _db = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;

  @override
  Stream<RemoteEntitlementSnapshot> watch(String uid) => _db
      .collection('entitlements')
      .doc(uid)
      .snapshots(includeMetadataChanges: true)
      .map((s) => RemoteEntitlementSnapshot(data: s.data(), fromCache: s.metadata.isFromCache));
}

/// Offline mirror (the `subscription_cache` table).
abstract interface class EntitlementCache {
  Future<Entitlement?> read(String uid);
  Future<void> write(String uid, ServerEntitlement value);
  Future<void> clear(String uid);
}

class SubscriptionTableEntitlementCache implements EntitlementCache {
  SubscriptionTableEntitlementCache(this._repo);
  final SubscriptionCacheRepository _repo;

  @override
  Future<Entitlement?> read(String uid) => _repo.read(uid);

  @override
  Future<void> write(String uid, ServerEntitlement value) async {
    final e = value.entitlement;
    final hash = value.purchaseTokenHash;
    final productId = e.productId;
    if (hash == null || productId == null) {
      // Nothing purchasable to mirror (e.g. status none).
      await _repo.clear(uid);
      return;
    }
    await _repo.write(
      userId: uid,
      entitlement: e,
      productId: productId,
      purchaseTokenReference: hash,
      verifiedAt: e.lastVerifiedAt ?? DateTime.now().toUtc(),
    );
  }

  @override
  Future<void> clear(String uid) => _repo.clear(uid);
}

/// Server-verified Daylight Plus entitlement (ARCHITECTURE §10).
abstract interface class EntitlementService {
  /// Entitlement of the signed-in user; [Entitlement.free] for guests.
  Stream<Entitlement> watch();
}

/// Guests / builds without Firebase are always on the free plan.
class FreeEntitlementService implements EntitlementService {
  const FreeEntitlementService();
  @override
  Stream<Entitlement> watch() => Stream<Entitlement>.value(Entitlement.free);
}

/// Emits the cached entitlement first (offline use), then live server
/// snapshots, mirroring each authoritative one to the cache.
///
/// * Signed out → free, always.
/// * A missing document served from Firestore's offline cache is ignored
///   (it says nothing about the server), so an offline start keeps using the
///   last verified snapshot — which itself only grants premium until its
///   `expiryDate` ([Entitlement.isPremiumAt]).
/// * A missing document confirmed by the server means no entitlement.
class FirestoreEntitlementService implements EntitlementService {
  FirestoreEntitlementService({
    required this._authState,
    required this._remote,
    required this._cache,
  });

  final Stream<AuthUser?> _authState;
  final EntitlementRemoteSource _remote;
  final EntitlementCache _cache;

  @override
  Stream<Entitlement> watch() {
    late StreamController<Entitlement> controller;
    StreamSubscription<AuthUser?>? authSub;
    StreamSubscription<Entitlement>? userSub;
    String? currentUid;
    var started = false;

    void emit(Entitlement e) {
      if (!controller.isClosed) controller.add(e);
    }

    controller = StreamController<Entitlement>(
      onListen: () {
        authSub = _authState.listen((user) {
          final uid = user?.uid;
          if (started && uid == currentUid) return;
          started = true;
          currentUid = uid;
          userSub?.cancel();
          userSub = null;
          if (uid == null) {
            emit(Entitlement.free);
            return;
          }
          userSub = _watchUser(uid).listen(emit, onError: (Object e, StackTrace st) {
            AppLogger.warning('Entitlement stream error.', e, st);
          });
        }, onError: (Object e, StackTrace st) {
          AppLogger.warning('Auth stream error in entitlement service.', e, st);
          emit(Entitlement.free);
        });
      },
      onCancel: () {
        unawaited(userSub?.cancel());
        unawaited(authSub?.cancel());
      },
    );
    return controller.stream.distinct();
  }

  /// Implemented with a controller (not `async*`) so cancelling never waits
  /// for the next remote event.
  Stream<Entitlement> _watchUser(String uid) {
    late StreamController<Entitlement> controller;
    StreamSubscription<RemoteEntitlementSnapshot>? remoteSub;
    var chain = Future<void>.value();

    void emit(Entitlement e) {
      if (!controller.isClosed) controller.add(e);
    }

    Future<void> handle(RemoteEntitlementSnapshot snap) async {
      final data = snap.data;
      if (data == null) {
        if (snap.fromCache) return; // unknown while offline
        await _safe(() => _cache.clear(uid));
        emit(Entitlement.free);
        return;
      }
      final parsed = ServerEntitlement.fromData(data);
      if (!snap.fromCache) await _safe(() => _cache.write(uid, parsed));
      emit(parsed.entitlement);
    }

    controller = StreamController<Entitlement>(
      onListen: () {
        chain = () async {
          Entitlement? cached;
          try {
            cached = await _cache.read(uid);
          } catch (e, st) {
            AppLogger.warning('Reading entitlement cache failed.', e, st);
          }
          emit(cached ?? Entitlement.free);
        }();
        remoteSub = _remote.watch(uid).listen(
          // Process snapshots in order, after the cache read.
          (snap) => chain = chain.then((_) => handle(snap)),
          onError: (Object e, StackTrace st) {
            // Offline / permission problems: keep the last value.
            AppLogger.warning('Entitlement listener failed; using cached entitlement.', e, st);
          },
        );
      },
      onCancel: () {
        final sub = remoteSub;
        remoteSub = null;
        unawaited(sub?.cancel());
      },
    );
    return controller.stream;
  }

  static Future<void> _safe(Future<void> Function() body) async {
    try {
      await body();
    } catch (e, st) {
      AppLogger.warning('Updating entitlement cache failed.', e, st);
    }
  }
}
