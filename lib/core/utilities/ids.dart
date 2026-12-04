import 'package:uuid/uuid.dart';

const Uuid _uuid = Uuid();

/// Generates a new random (v4) identifier for synced entities.
String newId() => _uuid.v4();

/// Identifier of the guest user before an account is linked.
const String kLocalUserId = 'local';
