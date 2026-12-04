/// Observable state of the sync engine.
sealed class SyncStatus {
  const SyncStatus();

  const factory SyncStatus.idle({DateTime? lastSyncedAt}) = SyncIdle;
  const factory SyncStatus.syncing() = SyncSyncing;
  const factory SyncStatus.offline() = SyncOffline;
  const factory SyncStatus.error(String message) = SyncError;
  const factory SyncStatus.disabled(String reason) = SyncDisabled;

  bool get isEnabled => this is! SyncDisabled;
}

final class SyncIdle extends SyncStatus {
  const SyncIdle({this.lastSyncedAt});
  final DateTime? lastSyncedAt;

  @override
  bool operator ==(Object other) => other is SyncIdle && other.lastSyncedAt == lastSyncedAt;
  @override
  int get hashCode => Object.hash(SyncIdle, lastSyncedAt);
  @override
  String toString() => 'SyncStatus.idle';
}

final class SyncSyncing extends SyncStatus {
  const SyncSyncing();
  @override
  bool operator ==(Object other) => other is SyncSyncing;
  @override
  int get hashCode => (SyncSyncing).hashCode;
  @override
  String toString() => 'SyncStatus.syncing';
}

final class SyncOffline extends SyncStatus {
  const SyncOffline();
  @override
  bool operator ==(Object other) => other is SyncOffline;
  @override
  int get hashCode => (SyncOffline).hashCode;
  @override
  String toString() => 'SyncStatus.offline';
}

final class SyncError extends SyncStatus {
  const SyncError(this.message);
  final String message;
  @override
  bool operator ==(Object other) => other is SyncError && other.message == message;
  @override
  int get hashCode => Object.hash(SyncError, message);
  @override
  String toString() => 'SyncStatus.error($message)';
}

final class SyncDisabled extends SyncStatus {
  const SyncDisabled(this.reason);
  final String reason;
  @override
  bool operator ==(Object other) => other is SyncDisabled && other.reason == reason;
  @override
  int get hashCode => Object.hash(SyncDisabled, reason);
  @override
  String toString() => 'SyncStatus.disabled($reason)';
}

/// Summary of one `syncNow()` call.
class SyncReport {
  const SyncReport({
    this.pushed = 0,
    this.failed = 0,
    this.pulled = 0,
    this.applied = 0,
    this.skipped = 0,
    this.offline = false,
    this.disabled = false,
  });

  /// Queue items uploaded successfully.
  final int pushed;

  /// Queue items that failed and stay queued for retry.
  final int failed;

  /// Remote rows received.
  final int pulled;

  /// Remote rows written locally (newer than local).
  final int applied;

  /// Remote rows ignored (local newer, or unusable).
  final int skipped;
  final bool offline;
  final bool disabled;

  @override
  String toString() =>
      'SyncReport(pushed: $pushed, failed: $failed, pulled: $pulled, applied: $applied, skipped: $skipped'
      '${offline ? ', offline' : ''}${disabled ? ', disabled' : ''})';
}
