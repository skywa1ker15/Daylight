import 'dart:async';

import 'package:daylight/core/services/billing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'fakes.dart';

const _product = 'daylight_plus';

PurchaseDetails _purchase(PurchaseStatus status, {String token = 'tok-1', bool pendingComplete = true, IAPError? error}) {
  final p = PurchaseDetails(
    purchaseID: 'GPA.1',
    productID: _product,
    verificationData: PurchaseVerificationData(
      localVerificationData: '{}',
      serverVerificationData: token,
      source: 'google_play',
    ),
    transactionDate: '1767225600000',
    status: status,
  )..pendingCompletePurchase = pendingComplete && (status == PurchaseStatus.purchased || status == PurchaseStatus.restored);
  if (error != null) p.error = error;
  return p;
}

PricingPhaseWrapper _phase(String price, int micros, String period, RecurrenceMode mode, {int cycles = 0}) =>
    PricingPhaseWrapper(
      billingCycleCount: cycles,
      billingPeriod: period,
      formattedPrice: price,
      priceAmountMicros: micros,
      priceCurrencyCode: 'ZAR',
      recurrenceMode: mode,
    );

List<GooglePlayProductDetails> _playProducts({bool withTrial = false}) =>
    GooglePlayProductDetails.fromProductDetails(ProductDetailsWrapper(
      description: 'Unlock everything',
      name: 'Daylight Plus',
      productId: _product,
      productType: ProductType.subs,
      title: 'Daylight Plus (Daylight)',
      subscriptionOfferDetails: [
        SubscriptionOfferDetailsWrapper(
          basePlanId: 'monthly',
          offerTags: const [],
          offerIdToken: 'base-token',
          pricingPhases: [_phase('R 29,99', 29990000, 'P1M', RecurrenceMode.infiniteRecurring)],
        ),
        if (withTrial)
          SubscriptionOfferDetailsWrapper(
            basePlanId: 'monthly',
            offerId: 'trial-7d',
            offerTags: const [],
            offerIdToken: 'trial-token',
            pricingPhases: [
              _phase('Free', 0, 'P7D', RecurrenceMode.finiteRecurring, cycles: 1),
              _phase('R 29,99', 29990000, 'P1M', RecurrenceMode.infiniteRecurring),
            ],
          ),
        SubscriptionOfferDetailsWrapper(
          basePlanId: 'yearly',
          offerTags: const [],
          offerIdToken: 'year-token',
          pricingPhases: [_phase('R 299,99', 299990000, 'P1Y', RecurrenceMode.infiniteRecurring)],
        ),
      ],
    ));

void main() {
  group('BillingPeriod', () {
    test('parses Play ISO periods', () {
      expect(BillingPeriod.tryParse('P1M')!.label, 'month');
      expect(BillingPeriod.tryParse('P1M')!.adverb, 'monthly');
      expect(BillingPeriod.tryParse('P3M')!.label, '3 months');
      expect(BillingPeriod.tryParse('P7D')!.label, '7 days');
      expect(BillingPeriod.tryParse('P1Y')!.adverb, 'yearly');
      expect(BillingPeriod.tryParse('1M'), isNull);
      expect(BillingPeriod.tryParse(null), isNull);
    });
  });

  group('offer selection (values only from Play)', () {
    test('base plan without trial → no trial reported', () {
      final offer = selectSubscriptionOffer(
        productId: _product,
        title: 'Daylight Plus',
        basePlanId: 'monthly',
        offers: const [
          PlayOfferInfo(basePlanId: 'monthly', offerId: null, offerToken: 't', phases: [
            PlayPricingPhase(
                formattedPrice: 'R 29,99',
                priceAmountMicros: 29990000,
                currencyCode: 'ZAR',
                billingPeriod: 'P1M',
                billingCycleCount: 0,
                isInfinite: true),
          ]),
        ],
      )!;
      expect(offer.formattedPrice, 'R 29,99');
      expect(offer.currencyCode, 'ZAR');
      expect(offer.billingPeriod.label, 'month');
      expect(offer.hasFreeTrial, isFalse);
      expect(offer.introductoryPrice, isNull);
      expect(offer.priceLabel, 'R 29,99 / month');
    });

    test('missing base plan → null', () {
      expect(selectSubscriptionOffer(productId: _product, title: 'x', basePlanId: 'monthly', offers: const []), isNull);
    });

    test('loadProducts reads GooglePlayProductDetails and prefers an eligible trial offer', () async {
      final store = FakeStoreClient()
        ..response = ProductDetailsResponse(productDetails: _playProducts(withTrial: true), notFoundIDs: const []);
      final billing = PlayBillingService(
          store: store, verifier: FakePurchaseVerifier(), currentUid: () => 'u1', productId: _product, basePlanId: 'monthly');
      final offer = (await billing.loadProducts())!;
      expect(offer.offerToken, 'trial-token');
      expect(offer.freeTrial!.period.label, '7 days');
      expect(offer.formattedPrice, 'R 29,99');
      expect(offer.priceAmountMicros, 29990000);
      expect(offer.productDetails, isA<GooglePlayProductDetails>());
      billing.dispose();
    });

    test('loadProducts without trial offer → base plan, no trial', () async {
      final store = FakeStoreClient()
        ..response = ProductDetailsResponse(productDetails: _playProducts(), notFoundIDs: const []);
      final billing = PlayBillingService(
          store: store, verifier: FakePurchaseVerifier(), currentUid: () => 'u1', productId: _product, basePlanId: 'monthly');
      final offer = (await billing.loadProducts())!;
      expect(offer.offerToken, 'base-token');
      expect(offer.hasFreeTrial, isFalse);
      billing.dispose();
    });

    test('product not found in Play → null', () async {
      final billing = PlayBillingService(
          store: FakeStoreClient(), verifier: FakePurchaseVerifier(), currentUid: () => 'u1', productId: _product, basePlanId: 'monthly');
      expect(await billing.loadProducts(), isNull);
      billing.dispose();
    });
  });

  group('purchase state machine', () {
    late FakeStoreClient store;
    late FakePurchaseVerifier verifier;
    late PlayBillingService billing;
    late List<PurchaseFlowState> states;
    late StreamSubscription<PurchaseFlowState> sub;
    String? uid;

    Future<void> pump() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    setUp(() {
      uid = 'user-1';
      store = FakeStoreClient();
      verifier = FakePurchaseVerifier();
      billing = PlayBillingService(
        store: store,
        verifier: verifier,
        currentUid: () => uid,
        productId: _product,
        basePlanId: 'monthly',
        restoreWindow: const Duration(milliseconds: 50),
      );
      states = [];
      sub = billing.purchaseStates.listen(states.add);
    });

    tearDown(() async {
      await sub.cancel();
      billing.dispose();
    });

    test('buy launches Play with the offer token and a hashed account id', () async {
      store.response = ProductDetailsResponse(productDetails: _playProducts(), notFoundIDs: const []);
      final offer = (await billing.loadProducts())!;
      await billing.buy(offer);
      final param = store.buyCalls.single as GooglePlayPurchaseParam;
      expect(param.offerToken, 'base-token');
      expect(param.applicationUserName, PlayBillingService.obfuscatedAccountId('user-1'));
      expect(param.applicationUserName, isNot(contains('user-1')));
      expect(param.applicationUserName, hasLength(64));
    });

    test('buy requires an account', () async {
      uid = null;
      store.response = ProductDetailsResponse(productDetails: _playProducts(), notFoundIDs: const []);
      final offer = (await billing.loadProducts())!;
      await billing.buy(offer);
      expect(store.buyCalls, isEmpty);
      expect(billing.state, const PurchaseFlowState.error(PlayBillingService.notSignedInMessage));
    });

    test('pending purchase → pending, never success, nothing completed', () async {
      store.purchases.add([_purchase(PurchaseStatus.pending)]);
      await pump();
      expect(states.last, const PurchaseFlowState.pending());
      expect(verifier.verifiedTokens, isEmpty);
      expect(store.completed, isEmpty);
    });

    test('purchased → verifying → success; completed only after verification', () async {
      verifier.gate = Completer<void>();
      final p = _purchase(PurchaseStatus.purchased);
      store.purchases.add([p]);
      await pump();
      expect(states.last, const PurchaseFlowState.verifying());
      expect(store.completed, isEmpty, reason: 'must not complete before the server answers');
      verifier.gate!.complete();
      await pump();
      expect(verifier.verifiedTokens, ['tok-1']);
      expect(store.completed, [p]);
      expect(states.last, const PurchaseFlowState.success());
    });

    test('verification failure does not unlock and does not complete the purchase', () async {
      verifier.error = const PurchaseVerificationException('Server unreachable.');
      store.purchases.add([_purchase(PurchaseStatus.purchased)]);
      await pump();
      expect(states.last, const PurchaseFlowState.error('Server unreachable.'));
      expect(states, isNot(contains(const PurchaseFlowState.success())));
      expect(store.completed, isEmpty);
    });

    test('backend not configured → purchase can never succeed', () async {
      final store = FakeStoreClient();
      final b = PlayBillingService(
        store: store,
        verifier: const UnavailablePurchaseVerifier(),
        currentUid: () => 'u',
        productId: _product,
        basePlanId: 'monthly',
      );
      expect(await b.isAvailable(), isFalse);
      store.purchases.add([_purchase(PurchaseStatus.purchased, token: 'tok-x')]);
      await pump();
      expect(b.state, isA<PurchaseError>());
      expect(store.completed, isEmpty);
      b.dispose();
    });

    test('verified but inactive (e.g. expired) → completed but not success', () async {
      verifier.result = const PurchaseVerification(entitled: false, status: 'expired');
      store.purchases.add([_purchase(PurchaseStatus.restored)]);
      await pump();
      expect(store.completed, hasLength(1));
      expect(states.last, const PurchaseFlowState.error('This subscription has expired.'));
    });

    test('cancelled by the user', () async {
      store.purchases.add([_purchase(PurchaseStatus.canceled)]);
      await pump();
      expect(states.last, const PurchaseFlowState.cancelled());
      expect(verifier.verifiedTokens, isEmpty);
    });

    test('Play error is mapped to a friendly message', () async {
      store.purchases.add([
        _purchase(PurchaseStatus.error,
            error: IAPError(source: 'google_play', code: 'purchase_error', message: 'BillingResponse.itemAlreadyOwned')),
      ]);
      await pump();
      expect((states.last as PurchaseError).message, contains('Restore purchases'));
      expect(store.completed, isEmpty);
    });

    test('purchases for other products are ignored', () async {
      final other = PurchaseDetails(
        productID: 'something_else',
        verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: 't', source: 'g'),
        transactionDate: null,
        status: PurchaseStatus.purchased,
      );
      store.purchases.add([other]);
      await pump();
      expect(states, [const PurchaseFlowState.idle()]);
    });

    test('restore verifies restored purchases', () async {
      store.restorable = [_purchase(PurchaseStatus.restored, token: 'tok-r')];
      await billing.restore();
      await pump();
      expect(store.restoreCalls.single, PlayBillingService.obfuscatedAccountId('user-1'));
      expect(verifier.verifiedTokens, ['tok-r']);
      expect(states.last, const PurchaseFlowState.success());
    });

    test('restore with nothing to restore', () async {
      await billing.restore();
      await pump();
      expect(states.last, const PurchaseFlowState.nothingToRestore());
      expect(verifier.verifiedTokens, isEmpty);
    });

    test('billing unavailable on device', () async {
      store.available = false;
      expect((await billing.availability()).isAvailable, isFalse);
      await billing.restore();
      expect(billing.state, const PurchaseFlowState.error(PlayBillingService.unavailableMessage));
      expect(await billing.loadProducts(), isNull);
    });

    test('manage subscription deep link', () {
      final uri = billing.manageSubscriptionUri;
      expect(uri.host, 'play.google.com');
      expect(uri.queryParameters, {'sku': _product, 'package': 'app.daylight.daylight'});
    });
  });
}
