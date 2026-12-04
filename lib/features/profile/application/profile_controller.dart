import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Profile edits from the Profile tab.
class ProfileController {
  ProfileController(this._ref);

  final Ref _ref;

  /// Max length of a display name (mirrors the repository's validation).
  static const int maxNameLength = TextLimits.displayName;

  /// Saves the display name; blank clears it. Throws `ValidationException`
  /// with a friendly message when invalid.
  Future<UserProfile> rename(String name) async {
    final repo = _ref.read(profileRepositoryProvider);
    final current = await repo.get();
    final trimmed = name.trim();
    return repo.update(current.copyWith(displayName: trimmed.isEmpty ? null : trimmed));
  }
}

final profileControllerProvider = Provider<ProfileController>(ProfileController.new);
