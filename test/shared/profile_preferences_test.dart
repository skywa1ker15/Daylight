import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:daylight/shared/repositories/preferences_repository.dart';
import 'package:daylight/shared/repositories/subscription_cache_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  group('ProfileRepository', () {
    test('creates the singleton guest profile on first access', () async {
      final p = await h.profile.get();
      expect(p.id, 'local');
      expect(p.isGuest, isTrue);
      expect(p.onboardingCompleted, isFalse);
      expect(p.morningMinutes, 420);
      expect((await h.profile.watch().first).id, 'local');
    });

    test('completeOnboarding stores answers and mirrors theme preference', () async {
      final p = await h.profile.completeOnboarding(
        goals: ['consistency'],
        interests: ['Reading', 'Fitness'],
        theme: ThemePreference.dark,
        morningMinutes: 390,
        eveningMinutes: 1290,
        displayName: ' Sam ',
      );
      expect(p.onboardingCompleted, isTrue);
      expect(p.interests, ['Reading', 'Fitness']);
      expect(p.displayName, 'Sam');
      expect(await h.prefs.getThemeMode(), ThemePreference.dark);
      expect(await h.queued('user_profiles'), {'local'});
    });

    test('validates display name and times', () async {
      final p = await h.profile.get();
      await expectLater(h.profile.update(p.copyWith(displayName: 'x' * 61)), throwsA(isA<ValidationException>()));
      await expectLater(h.profile.update(p.copyWith(morningMinutes: -1)), throwsA(isA<ValidationException>()));
    });

    test('linkAccount sets owner for new rows', () async {
      await h.profile.linkAccount(uid: 'uid-1', email: 'a@b.c');
      final p = await h.profile.get();
      expect(p.ownerId, 'uid-1');
      final task = await h.tasks.add('t', h.today);
      expect(task.userId, 'uid-1');
      await h.profile.unlinkAccount();
      expect((await h.profile.get()).isGuest, isTrue);
    });
  });

  group('PreferencesRepository', () {
    test('typed booleans with defaults', () async {
      expect(await h.prefs.analyticsConsent(), isFalse);
      expect(await h.prefs.morningReminderEnabled(), isTrue);
      await h.prefs.setAnalyticsConsent(true);
      expect(await h.prefs.analyticsConsent(), isTrue);
      expect(await h.prefs.watchBool(PreferenceKeys.analyticsConsent).first, isTrue);
    });

    test('watch emits changes; null removes', () async {
      final expectation = expectLater(h.prefs.watch('onboarding_step'), emitsInOrder([null, '2', null]));
      await Future<void>.delayed(Duration.zero);
      await h.prefs.setOnboardingStep(2);
      await Future<void>.delayed(Duration.zero);
      await h.prefs.setString('onboarding_step', null);
      await expectation;
    });

    test('theme mode updates profile too', () async {
      await h.profile.get();
      await h.prefs.setThemeMode(ThemePreference.light);
      expect((await h.profile.get()).preferredTheme, ThemePreference.light);
      expect(await h.prefs.watchThemeMode().first, ThemePreference.light);
    });

    test('accent colours require premium except amber', () async {
      await h.profile.get();
      expect(await h.prefs.getAccentKey(), 'amber');
      await expectLater(h.prefs.setAccentKey('ocean', isPremium: false), throwsA(isA<LimitReachedException>()));
      await h.prefs.setAccentKey('ocean', isPremium: true);
      expect(await h.prefs.watchAccentKey().first, 'ocean');
      expect((await h.profile.get()).accentKey, 'ocean');
    });

    test('lastSyncAt parses stored milliseconds', () async {
      expect(await h.prefs.lastSyncAt(), isNull);
      await h.prefs.setInt(PreferenceKeys.lastSyncAt, 1000);
      expect((await h.prefs.lastSyncAt())!.millisecondsSinceEpoch, 1000);
    });
  });

  group('Entitlement & SubscriptionCacheRepository', () {
    final now = DateTime.utc(2026, 3, 11);

    test('isPremium only for granting statuses with a future expiry', () {
      Entitlement e(EntitlementStatus s, DateTime? expiry) => Entitlement(status: s, expiryDate: expiry);
      final future = now.add(const Duration(days: 3));
      final past = now.subtract(const Duration(days: 1));
      expect(e(EntitlementStatus.active, future).isPremiumAt(now), isTrue);
      expect(e(EntitlementStatus.inGracePeriod, future).isPremiumAt(now), isTrue);
      expect(e(EntitlementStatus.canceled, future).isPremiumAt(now), isTrue);
      expect(e(EntitlementStatus.canceled, past).isPremiumAt(now), isFalse);
      expect(e(EntitlementStatus.active, past).isPremiumAt(now), isFalse);
      expect(e(EntitlementStatus.active, null).isPremiumAt(now), isFalse);
      for (final s in [
        EntitlementStatus.expired,
        EntitlementStatus.revoked,
        EntitlementStatus.onHold,
        EntitlementStatus.paused,
        EntitlementStatus.pending,
        EntitlementStatus.none,
      ]) {
        expect(e(s, future).isPremiumAt(now), isFalse, reason: s.name);
      }
      expect(Entitlement.free.isPremium, isFalse);
    });

    test('cache stores only a SHA-256 token reference', () async {
      final repo = SubscriptionCacheRepository(h.db);
      final ent = Entitlement(status: EntitlementStatus.active, expiryDate: now.add(const Duration(days: 30)));
      await expectLater(
        repo.write(userId: 'u', entitlement: ent, productId: 'daylight_plus', purchaseTokenReference: 'raw-token', verifiedAt: now),
        throwsA(isA<ValidationException>()),
      );
      await repo.write(
        userId: 'u',
        entitlement: ent,
        productId: 'daylight_plus',
        purchaseTokenReference: 'a' * 64,
        verifiedAt: now,
      );
      final read = await repo.read('u');
      expect(read!.status, EntitlementStatus.active);
      expect(read.isPremiumAt(now), isTrue);
      expect(read.lastVerifiedAt, now);
      await repo.clear('u');
      expect(await repo.read('u'), isNull);
    });
  });
}
