import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import '../utils/secure_storage_helper.dart';

// ── Product IDs ───────────────────────────────────────────────────────────────
const zenitProLifetimeProductId = 'zenit_pro_lifetime';
const zenitProMonthlyProductId = 'zenit_pro_monthly'; // NEW
const zenitProYearlyProductId = 'zenit_pro_yearly'; // NEW

const _proProductOrder = [
  zenitProMonthlyProductId,
  zenitProYearlyProductId,
  zenitProLifetimeProductId,
];

bool _isRegularPlayOffer(GooglePlayProductDetails product) {
  final details = product.productDetails;
  if (product.id == zenitProLifetimeProductId) {
    return details.productType == ProductType.inapp;
  }
  final expectedPeriod = switch (product.id) {
    zenitProMonthlyProductId => 'P1M',
    zenitProYearlyProductId => 'P1Y',
    _ => null,
  };
  final index = product.subscriptionIndex;
  if (expectedPeriod == null ||
      index == null ||
      details.productType != ProductType.subs) {
    return false;
  }
  final offer = details.subscriptionOfferDetails?[index];
  if (offer == null ||
      offer.offerId != null ||
      offer.installmentPlanDetails != null ||
      offer.pricingPhases.length != 1 ||
      offer.offerIdToken.isEmpty) {
    return false;
  }
  final phase = offer.pricingPhases.single;
  final periodMatches =
      phase.billingPeriod == expectedPeriod ||
      (expectedPeriod == 'P1Y' && phase.billingPeriod == 'P12M');
  return periodMatches &&
      phase.recurrenceMode == RecurrenceMode.infiniteRecurring;
}

/// Select the single standard rate the launch screen can describe accurately.
@visibleForTesting
List<ProductDetails> selectZenitProProducts(
  Iterable<ProductDetails> products, {
  required bool isAndroid,
}) {
  final selected = <ProductDetails>[];
  for (final id in _proProductOrder) {
    final matches = products
        .where(
          (p) =>
              p.id == id &&
              (!isAndroid ||
                  (p is GooglePlayProductDetails && _isRegularPlayOffer(p))),
        )
        .take(2)
        .toList();
    if (matches.length == 1) selected.add(matches.single);
  }
  return selected;
}

const zenitFreeHabitLimit = 5;
const zenitFreeActiveTaskLimit = 10;

// ── Everything below this line is unchanged until noted ───────────────────────

enum ProGateReason {
  entitlementUnavailable,
  noProEntitlement,
  freeLimitReached,
}

class ProGateDecision {
  const ProGateDecision({required this.allowed, this.reason, this.message});
  final bool allowed;
  final ProGateReason? reason;
  final String? message;
}

class ProFeatureLimitException implements Exception {
  const ProFeatureLimitException(this.message);
  final String message;
  @override
  String toString() => message;
}

// ── Providers ─────────────────────────────────────────────────────────────────

final proAccessProvider = AsyncNotifierProvider<ProAccessNotifier, bool>(
  ProAccessNotifier.new,
);

// CHANGED: was proProductDetailsProvider (single). Now returns all 3 products.
final allProProductsProvider = FutureProvider<List<ProductDetails>>((
  ref,
) async {
  final notifier = ref.read(proAccessProvider.notifier);
  return notifier.getAllProProducts();
});

// KEPT for any existing code that uses it — now just returns the lifetime product
final proProductDetailsProvider = FutureProvider<ProductDetails?>((ref) async {
  final products = await ref.watch(allProProductsProvider.future);
  try {
    return products.firstWhere((p) => p.id == zenitProLifetimeProductId);
  } catch (_) {
    return null;
  }
});

final storeAvailabilityProvider = FutureProvider<bool>((ref) async {
  final notifier = ref.read(proAccessProvider.notifier);
  return notifier.isStoreAvailable();
});

final devModeProvider = AsyncNotifierProvider<DevModeNotifier, bool>(
  DevModeNotifier.new,
);

class DevModeNotifier extends AsyncNotifier<bool> {
  static const _devModeKey = 'setting_dev_mode_enabled';

  @override
  Future<bool> build() async {
    if (!kDebugMode) return false;
    return await SecureStorageHelper.getBool(_devModeKey) ?? false;
  }

  Future<void> setDevMode(bool enabled) async {
    if (!kDebugMode) return;
    await SecureStorageHelper.setBool(_devModeKey, enabled);
    state = AsyncData(enabled);
    if (!enabled) ref.read(proAccessProvider.notifier).clearTestingOverride();
  }

  Future<void> toggleDevMode() async {
    final current = state.value ?? false;
    await setDevMode(!current);
  }
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class ProAccessNotifier extends AsyncNotifier<bool> {
  static const _iosProKey = 'entitlement_ios_pro_purchased';
  static const _proProductIds = {
    zenitProLifetimeProductId,
    zenitProMonthlyProductId,
    zenitProYearlyProductId,
  };

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  Future<void>? _ownershipRefresh;
  bool _storeHasPro = false;
  bool _hasPendingPlayPro = false;
  bool _launchingPurchase = false;
  bool? _testingOverride;
  static const _debugProEnabled =
      kDebugMode && bool.fromEnvironment('ZENIT_DEBUG_PRO');

  bool get _hasPro =>
      (kDebugMode ? _testingOverride : null) ??
      (_debugProEnabled || _storeHasPro);

  @override
  Future<bool> build() async {
    ref.onDispose(() {
      _purchaseSubscription?.cancel();
      _purchaseSubscription = null;
    });
    // The old shared flag could contain a simulated or expired purchase.
    _storeHasPro =
        Platform.isIOS &&
        (await SecureStorageHelper.getBool(_iosProKey) ?? false);
    return _hasPro;
  }

  Future<bool> isStoreAvailable() async {
    try {
      return await _iap.isAvailable();
    } catch (_) {
      return false;
    }
  }

  // NEW: replaces getProProductDetails() — fetches all 3 products
  Future<List<ProductDetails>> getAllProProducts() async {
    final isAvailable = await isStoreAvailable();
    if (!isAvailable) return [];

    _startPurchaseListener();

    ProductDetailsResponse response;
    try {
      response = await _iap.queryProductDetails({
        zenitProLifetimeProductId,
        zenitProMonthlyProductId,
        zenitProYearlyProductId,
      });
    } catch (_) {
      return [];
    }

    if (response.error != null || response.productDetails.isEmpty) return [];

    return selectZenitProProducts(
      response.productDetails,
      isAndroid: Platform.isAndroid,
    );
  }

  // KEPT for backward compat
  Future<ProductDetails?> getProProductDetails() async {
    final products = await getAllProProducts();
    try {
      return products.firstWhere((p) => p.id == zenitProLifetimeProductId);
    } catch (_) {
      return null;
    }
  }

  // CHANGED: was buyProLifetime(). Now takes any ProductDetails.
  Future<void> buyPro(ProductDetails product) async {
    if (_launchingPurchase) {
      throw StateError('A purchase is already opening.');
    }
    if (!_proProductIds.contains(product.id) ||
        (Platform.isAndroid &&
            (product is! GooglePlayProductDetails ||
                !_isRegularPlayOffer(product)))) {
      throw StateError('This plan is not available. Refresh and try again.');
    }
    _launchingPurchase = true;
    try {
      if (!await isStoreAvailable()) {
        throw StateError('Store is not available on this device.');
      }
      _startPurchaseListener();
      if (Platform.isAndroid) {
        await _refreshPlayOwnership();
        if (_storeHasPro) {
          throw StateError('ZENiT Pro is already active on this Play account.');
        }
        if (_hasPendingPlayPro) {
          throw StateError(
            'A Pro payment is pending. Check Google Play before retrying.',
          );
        }
      }

      // The Android plugin forwards the offer token on GooglePlayProductDetails.
      final started = await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!started) {
        throw StateError(
          'The store did not open checkout. Refresh and try again.',
        );
      }
    } finally {
      _launchingPurchase = false;
    }
  }

  // KEPT for backward compat — just calls buyPro with the lifetime product
  Future<void> buyProLifetime() async {
    final product = await getProProductDetails();
    if (product == null) {
      throw StateError('ZENiT Pro is not available right now.');
    }
    await buyPro(product);
  }

  // UNCHANGED
  Future<void> restorePurchases() async {
    final isAvailable = await isStoreAvailable();
    if (!isAvailable) {
      throw StateError('Store is not available on this device.');
    }
    _startPurchaseListener();
    if (Platform.isAndroid) {
      await _refreshPlayOwnership();
    } else {
      await _iap.restorePurchases();
    }
  }

  // UNCHANGED
  Future<void> reconcileEntitlement() async {
    try {
      await restorePurchases();
    } catch (error) {
      debugPrint('Pro ownership refresh failed: $error');
    }
  }

  Future<void> _refreshPlayOwnership() async {
    final inProgress = _ownershipRefresh;
    if (inProgress != null) return inProgress;
    final refresh = _queryPlayOwnership();
    _ownershipRefresh = refresh;
    try {
      await refresh;
    } finally {
      _ownershipRefresh = null;
    }
  }

  Future<void> _queryPlayOwnership() async {
    await future;
    final play = _iap
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await play.queryPastPurchases();
    final error = result.error;
    if (error != null) throw StateError(error.message);
    final owned = result.pastPurchases.where(_isCompletedProPurchase).toList();
    _hasPendingPlayPro = result.pastPurchases.any(
      (purchase) =>
          _proProductIds.contains(purchase.productID) &&
          purchase.status == PurchaseStatus.pending,
    );
    _storeHasPro = owned.isNotEmpty;
    _publishAccess();
    for (final purchase in owned) {
      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
  }

  // UNCHANGED
  ProGateDecision ambientViewDecision() => _resolveEntitlementFailClosed();

  ProGateDecision reminderDecision() {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message: 'Pro entitlement is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    return const ProGateDecision(
      allowed: false,
      reason: ProGateReason.noProEntitlement,
      message: 'Upgrade to ZENiT Pro to use reminders and notifications.',
    );
  }

  ProGateDecision habitCreationDecision(int existingHabitCount) {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message: 'Pro entitlement is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    if (existingHabitCount >= zenitFreeHabitLimit) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.freeLimitReached,
        message:
            'Free plan limit reached: up to 5 habits. Upgrade to ZENiT Pro for unlimited habits.',
      );
    }
    return const ProGateDecision(allowed: true);
  }

  ProGateDecision taskCreationDecision(int activeTaskCount) {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message: 'Pro entitlement is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    if (activeTaskCount >= zenitFreeActiveTaskLimit) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.freeLimitReached,
        message:
            'Free plan limit reached: up to 10 active tasks. Upgrade to ZENiT Pro for unlimited tasks.',
      );
    }
    return const ProGateDecision(allowed: true);
  }

  Future<void> enforceHabitCreationLimit(int existingHabitCount) async {
    final decision = habitCreationDecision(existingHabitCount);
    if (!decision.allowed) {
      throw ProFeatureLimitException(
        decision.message ?? 'Pro entitlement is unavailable right now.',
      );
    }
  }

  Future<void> enforceTaskCreationLimit(int activeTaskCount) async {
    final decision = taskCreationDecision(activeTaskCount);
    if (!decision.allowed) {
      throw ProFeatureLimitException(
        decision.message ?? 'Pro entitlement is unavailable right now.',
      );
    }
  }

  // CHANGED: now accepts all 3 product IDs
  void _startPurchaseListener() {
    if (_purchaseSubscription != null) return;
    _purchaseSubscription = _iap.purchaseStream.listen(
      (purchases) => unawaited(_handlePurchases(purchases)),
      onError: (Object error) => debugPrint('Purchase update failed: $error'),
    );
  }

  bool _isCompletedProPurchase(PurchaseDetails purchase) {
    return _proProductIds.contains(purchase.productID) &&
        (purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored);
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    try {
      final completed = purchases.where(_isCompletedProPurchase);
      if (completed.isEmpty) return;
      if (Platform.isAndroid) {
        // An earlier query may have started before the purchase completed.
        await _ownershipRefresh?.then<void>((_) {}, onError: (Object _) {});
        await _refreshPlayOwnership();
        return;
      }
      await future;
      await SecureStorageHelper.setBool(_iosProKey, true);
      _storeHasPro = true;
      _publishAccess();
      for (final purchase in completed) {
        if (purchase.pendingCompletePurchase) {
          await _iap.completePurchase(purchase);
        }
      }
    } catch (error) {
      debugPrint('Could not process Pro purchases: $error');
    }
  }

  /// Developer / testing helper to set Pro entitlement directly
  Future<void> setProForTesting(bool isPro) async {
    if (!kDebugMode || ref.read(devModeProvider).value != true) return;
    await future;
    if (ref.read(devModeProvider).value != true) return;
    _testingOverride = isPro;
    _publishAccess();
  }

  void clearTestingOverride() {
    if (!kDebugMode || _testingOverride == null) return;
    _testingOverride = null;
    _publishAccess();
  }

  void _publishAccess() {
    final hasPro = _hasPro;
    if (ref.mounted && state.value != hasPro) state = AsyncData(hasPro);
  }

  /// Developer / testing helper to toggle Pro entitlement
  Future<void> toggleProForTesting() async {
    final current = state.value ?? false;
    await setProForTesting(!current);
  }

  ProGateDecision _resolveEntitlementFailClosed() {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message: 'Pro entitlement is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    return const ProGateDecision(
      allowed: false,
      reason: ProGateReason.noProEntitlement,
    );
  }
}
