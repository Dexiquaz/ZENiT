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
      formattedPrice: '₹99',
      priceAmountMicros: 99000000,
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
    description: 'Monthly subscription',
    name: id,
    productId: id,
    productType: ProductType.subs,
    subscriptionOfferDetails: offers,
    title: id,
  ),
);

void main() {
  test(
    'selects only the standard recurring monthly offer and rejects legacy plans',
    () {
      final legacyLifetime = GooglePlayProductDetails.fromProductDetails(
        const ProductDetailsWrapper(
          description: 'Lifetime',
          name: 'Lifetime',
          productId: 'zenit_pro_lifetime',
          productType: ProductType.inapp,
          oneTimePurchaseOfferDetails: OneTimePurchaseOfferDetailsWrapper(
            formattedPrice: '₹999',
            priceAmountMicros: 999000000,
            priceCurrencyCode: 'INR',
          ),
          title: 'Lifetime',
        ),
      ).single;

      final plans = selectZenitProProducts([
        legacyLifetime,
        ..._subscription('zenit_pro_yearly', [_offer('P1Y', 'year')]),
        ..._subscription(zenitProMonthlyProductId, [
          _offer('P1M', 'intro', offerId: 'promo'),
          _offer('P1Y', 'mislabeled'),
          _offer('P1M', 'prepaid', recurrenceMode: RecurrenceMode.nonRecurring),
          _offer('P1M', 'month'),
        ]),
      ], isAndroid: true).cast<GooglePlayProductDetails>();

      expect(plans.map((product) => product.id), [zenitProMonthlyProductId]);
      expect(plans.single.offerToken, 'month');
      expect(plans.single.price, '₹99');
    },
  );

  test('hides ambiguous monthly offers rather than picking arbitrarily', () {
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
