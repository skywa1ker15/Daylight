import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../sync/sync_engine.dart';
import 'app_logger.dart';

/// Result of linking local data to a signed-in account.
enum AccountLinkOutcome {
  /// Guest data now belongs to the account (re-keyed and queued for upload).
  linked,

  /// Local data already belonged to this account; nothing to do.
  alreadyLinked,

  /// Local data belongs to a *different* account. Nothing was changed; the
  /// UI must ask whether to replace the local data
  /// ([AccountLinkService.replaceLocalDataWithAccount]) or sign out again.
  belongsToAnotherAccount,
}

/// Guest → account linking (ARCHITECTURE §10).
abstract interface class AccountLinkService {
  /// Call after every successful sign-in / registration.
  Future<AccountLinkOutcome> linkAfterSignIn(String uid);

  /// Discards this device's data (which belongs to another account) and
  /// prepares a fresh pull for [uid].
  Future<void> replaceLocalDataWithAccount(String uid);

  /// After sign-out: optionally remove the account's data from this device.
  Future<void> handleSignOut({required bool removeLocalData});
}

class DefaultAccountLinkService implements AccountLinkService {
  DefaultAccountLinkService({required this._db, required SyncEngine syncEngine}) : _sync = syncEngine;

  final AppDatabase _db;
  final SyncEngine _sync;

  static const String guestUserId = 'local';

  Future<String?> _linkedUid() async {
    final row = await (_db.select(_db.userProfiles)..limit(1)).getSingleOrNull();
    return row?.remoteUid;
  }

  Future<bool> _hasGuestRows() async {
    const tables = ['habits', 'habit_completions', 'routines', 'routine_completions', 'day_tasks', 'daily_resets'];
    for (final t in tables) {
      final rows = await _db
          .customSelect('SELECT 1 FROM $t WHERE user_id = ? LIMIT 1', variables: [Variable.withString(guestUserId)])
          .get();
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  @override
  Future<AccountLinkOutcome> linkAfterSignIn(String uid) async {
    final linked = await _linkedUid();
    if (linked != null && linked != uid) {
      final guestRows = await _hasGuestRows();
      final anyData = guestRows || await _hasAnyUserRows(linked);
      if (anyData) return AccountLinkOutcome.belongsToAnotherAccount;
    }
    if (linked == uid && !await _hasGuestRows()) {
      // Ensure anything still dirty gets uploaded once the gateway is ready.
      await _sync.enqueueAllDirty();
      return AccountLinkOutcome.alreadyLinked;
    }
    await _db.reassignUser(guestUserId, uid);
    await _db.markAllDirty();
    final queued = await _sync.enqueueAllDirty();
    AppLogger.info('Linked local data to account ($queued rows queued for cloud backup).');
    // Upload/pull starts as soon as the gateway is enabled (signed in +
    // Daylight Plus + Firebase configured); otherwise the queue waits.
    if (_sync.isEnabled) await _sync.syncNow();
    return AccountLinkOutcome.linked;
  }

  Future<bool> _hasAnyUserRows(String uid) async {
    final rows = await _db
        .customSelect('SELECT 1 FROM habits WHERE user_id = ? AND deleted_at IS NULL LIMIT 1',
            variables: [Variable.withString(uid)])
        .get();
    if (rows.isNotEmpty) return true;
    final routines = await _db
        .customSelect('SELECT 1 FROM routines WHERE user_id = ? AND deleted_at IS NULL LIMIT 1',
            variables: [Variable.withString(uid)])
        .get();
    return routines.isNotEmpty;
  }

  @override
  Future<void> replaceLocalDataWithAccount(String uid) async {
    await _sync.clearQueue();
    await _db.wipeAllData();
    await _sync.resetCursors();
    // A placeholder profile linked to the account. updatedAt = 0 and not
    // dirty, so the account's cloud profile always wins when it is pulled.
    await _db.into(_db.userProfiles).insertOnConflictUpdate(UserProfilesCompanion.insert(
          id: guestUserId,
          remoteUid: Value(uid),
          createdAt: DateTime.now().millisecondsSinceEpoch,
          onboardingCompleted: const Value(true),
          updatedAt: 0,
          dirty: const Value(false),
        ));
    if (_sync.isEnabled) await _sync.syncNow();
  }

  @override
  Future<void> handleSignOut({required bool removeLocalData}) async {
    if (!removeLocalData) return;
    await _sync.clearQueue();
    await _db.wipeAllData();
    await _sync.resetCursors();
    await _db.customUpdate('UPDATE user_profiles SET remote_uid = NULL', updates: {_db.userProfiles});
  }
}
