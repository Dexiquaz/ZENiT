import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';

SubscriptionOfferDetailsWrapper _offer(
  String period,
  String token, {
  String? offerId,
  RecurrenceMode recurrenceMode = RecurrenceMode.infiniteRecurring,
}) => SubscriptionOfferDetailsWrapper(
  basePlanId: token,
  offerId: offerId,
  offerTags: const [],
  offerIdToken: token,
  pricingPhases: [
    PricingPhaseWrapper(
      billingCycleCount: 0,
      billingPeriod: period,
      formattedPrice: 'INR 100',
      priceAmountMicros: 100000000,
      priceCurrencyCode: 'INR',
      recurrenceMode: recurrenceMode,
    ),
  ],
);

List<GooglePlayProductDetails> _subscription(
  String id,
  List<SubscriptionOfferDetailsWrapper> offers,
) => GooglePlayProductDetails.fromProductDetails(
  ProductDetailsWrapper(
    description: 'Subscription',
    name: id,
    productId: id,
    productType: ProductType.subs,
    subscriptionOfferDetails: offers,
    title: id,
  ),
);

void main() {
  test('selects one regular price per tier and retains the matching offer', () {
    final lifetime = GooglePlayProductDetails.fromProductDetails(
      const ProductDetailsWrapper(
        description: 'Lifetime',
        name: 'Lifetime',
        productId: zenitProLifetimeProductId,
        productType: ProductType.inapp,
        oneTimePurchaseOfferDetails: OneTimePurchaseOfferDetailsWrapper(
          formattedPrice: 'INR 1000',
          priceAmountMicros: 1000000000,
          priceCurrencyCode: 'INR',
        ),
        title: 'Lifetime',
      ),
    ).single;
    final plans = selectZenitProProducts([
      lifetime,
      ..._subscription(zenitProYearlyProductId, [_offer('P1Y', 'year')]),
      ..._subscription(zenitProMonthlyProductId, [
        _offer('P1M', 'intro', offerId: 'promo'),
        _offer('P1Y', 'mislabeled'),
        _offer('P1M', 'prepaid', recurrenceMode: RecurrenceMode.nonRecurring),
        _offer('P1M', 'month'),
      ]),
    ], isAndroid: true).cast<GooglePlayProductDetails>();

    expect(plans.map((product) => product.id), [
      zenitProMonthlyProductId,
      zenitProYearlyProductId,
      zenitProLifetimeProductId,
    ]);
    expect(plans.map((product) => product.offerToken), ['month', 'year', null]);
  });

  test('hides ambiguous plans rather than picking an arbitrary offer', () {
    final plans = selectZenitProProducts(
      _subscription(zenitProMonthlyProductId, [
        _offer('P1M', 'base-a'),
        _offer('P1M', 'base-b'),
      ]),
      isAndroid: true,
    );
    expect(plans, isEmpty);
  });
}
