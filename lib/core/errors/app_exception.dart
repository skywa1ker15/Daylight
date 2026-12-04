/// Application exception hierarchy.
///
/// Every exception carries a [userMessage] that is safe to show in the UI
/// (it never contains personal data or raw stack details).
sealed class AppException implements Exception {
  const AppException(this.userMessage);

  /// Human-readable message suitable for display.
  final String userMessage;

  @override
  String toString() => '$runtimeType: $userMessage';
}

/// Input failed validation (empty name, too long, invalid schedule, ...).
class ValidationException extends AppException {
  const ValidationException(this.field, String userMessage) : super(userMessage);

  /// Name of the offending field, e.g. `name`, `title`, `schedule`.
  final String field;
}

/// A free-plan limit prevents the action. [kind] identifies the limit.
class LimitReachedException extends AppException {
  const LimitReachedException({
    required this.kind,
    required this.limit,
    required this.current,
    required String userMessage,
  }) : super(userMessage);

  final LimitKind kind;
  final int limit;
  final int current;
}

/// The kinds of free-plan limits enforced by the data layer.
enum LimitKind { activeHabits, customRoutines, accentColor }

/// A referenced entity does not exist (or was deleted).
class NotFoundException extends AppException {
  const NotFoundException(this.entity, this.id)
      : super('This item no longer exists.');

  final String entity;
  final String id;
}

/// The requested operation is not allowed in the entity's current state
/// (e.g. toggling a step on a finished routine run).
class InvalidStateException extends AppException {
  const InvalidStateException(super.userMessage);
}

/// Local storage failed.
class StorageException extends AppException {
  const StorageException([super.userMessage = 'Something went wrong saving your data.']);
}

/// A remote sync call failed. [isOffline] is true when the failure was caused
/// by missing connectivity (the platform gateway should throw
/// `SyncException.offline()` in that case).
class SyncException extends AppException {
  const SyncException(super.userMessage, {this.isOffline = false, this.isPermanent = false});

  const SyncException.offline()
      : isOffline = true,
        isPermanent = false,
        super('You appear to be offline.');

  final bool isOffline;

  /// When true the item will not be retried (e.g. permission denied).
  final bool isPermanent;
}
