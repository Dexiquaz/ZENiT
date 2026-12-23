import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../utils/secure_storage_helper.dart';

// ── Single paid plan (Point 14) ───────────────────────────────────────────────
const zenitProMonthlyProductId = 'zenit_pro_monthly';
const zenitFreeHabitLimit = 5;
const zenitFreeActiveTaskLimit = 15;

const _settingsChannel = MethodChannel('zenit/settings');
const _proProductIds = {zenitProMonthlyProductId};

bool _isRegularPlayMonthlyOffer(GooglePlayProductDetails product) {
  final details = product.productDetails;
  final index = product.subscriptionIndex;
  if (product.id != zenitProMonthlyProductId ||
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
  return phase.billingPeriod == 'P1M' &&
      phase.recurrenceMode == RecurrenceMode.infiniteRecurring;
}

/// Select the single standard monthly Play subscription offer.
/// Rejects legacy plans, promos, prepaid offers, and ambiguous base plans.
@visibleForTesting
List<ProductDetails> selectZenitProProducts(
  Iterable<ProductDetails> products, {
  required bool isAndroid,
}) {
  final matches = products
      .where(
        (p) =>
            p.id == zenitProMonthlyProductId &&
            (!isAndroid ||
                (p is GooglePlayProductDetails &&
                    _isRegularPlayMonthlyOffer(p))),
      )
      .take(2)
      .toList();
  return matches.length == 1 ? matches : const [];
}

// ── Ownership & gate models ───────────────────────────────────────────────────

enum ProOwnershipStatus {
  unknown,
  free,
  active,
  pending,
  expired,
  offline,
  devSimulated,
}

class ProEntitlementSnapshot {
  const ProEntitlementSnapshot({
    required this.status,
    required this.hasProAccess,
    this.productId,
    this.isStoreAvailable,
    this.lastCheckedAt,
    this.message,
  });

  final ProOwnershipStatus status;
  final bool hasProAccess;
  final String? productId;
  final bool? isStoreAvailable;
  final DateTime? lastCheckedAt;
  final String? message;

  bool get isSubscriber =>
      status == ProOwnershipStatus.active ||
      status == ProOwnershipStatus.devSimulated ||
      (status == ProOwnershipStatus.offline && hasProAccess);
}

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

// ── Store abstraction for deterministic testing ───────────────────────────────

class PlayOwnershipResult {
  const PlayOwnershipResult({
    required this.ownedPurchases,
    required this.hasPendingPro,
    this.errorMessage,
  });

  final List<PurchaseDetails> ownedPurchases;
  final bool hasPendingPro;
  final String? errorMessage;
}

abstract class ProStoreBackend {
  bool get isAndroid;
  bool get isIOS;
  Stream<List<PurchaseDetails>> get purchaseStream;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);
  Future<bool> buySubscription(ProductDetails product);
  Future<void> restorePurchases();
  Future<PlayOwnershipResult> queryPlayOwnership();
  Future<void> completePurchase(PurchaseDetails purchase);
  Future<bool> openSubscriptionManagement(String productId);
}

class _InAppPurchaseStoreBackend implements ProStoreBackend {
  const _InAppPurchaseStoreBackend();

  InAppPurchase get _iap => InAppPurchase.instance;

  @override
  bool get isAndroid => Platform.isAndroid;

  @override
  bool get isIOS => Platform.isIOS;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _iap.purchaseStream;

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) =>
      _iap.queryProductDetails(ids);

  @override
  Future<bool> buySubscription(ProductDetails product) => _iap.buyNonConsumable(
    purchaseParam: PurchaseParam(productDetails: product),
  );

  @override
  Future<void> restorePurchases() => _iap.restorePurchases();

  @override
  Future<PlayOwnershipResult> queryPlayOwnership() async {
    final play = _iap
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await play.queryPastPurchases();
    if (result.error != null) {
      return PlayOwnershipResult(
        ownedPurchases: const [],
        hasPendingPro: false,
        errorMessage: result.error!.message,
      );
    }
    final owned = result.pastPurchases
        .where(
          (purchase) =>
              _proProductIds.contains(purchase.productID) &&
              (purchase.status == PurchaseStatus.purchased ||
                  purchase.status == PurchaseStatus.restored),
        )
        .toList();
    final hasPending = result.pastPurchases.any(
      (purchase) =>
          _proProductIds.contains(purchase.productID) &&
          purchase.status == PurchaseStatus.pending,
    );
    return PlayOwnershipResult(
      ownedPurchases: owned,
      hasPendingPro: hasPending,
    );
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);

  @override
  Future<bool> openSubscriptionManagement(String productId) async {
    if (!Platform.isAndroid) return false;
    try {
      final opened = await _settingsChannel.invokeMethod<bool>(
        'openSubscriptionManagement',
        {'productId': productId},
      );
      return opened == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

// ── Providers ─────────────────────────────────────────────────────────────────

final proStoreBackendProvider = Provider<ProStoreBackend>(
  (_) => const _InAppPurchaseStoreBackend(),
);

final _proStatusRevisionProvider =
    NotifierProvider<_ProStatusRevisionNotifier, int>(
      _ProStatusRevisionNotifier.new,
    );

class _ProStatusRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() {
    if (ref.mounted) state = state + 1;
  }
}

final proAccessProvider = AsyncNotifierProvider<ProAccessNotifier, bool>(
  ProAccessNotifier.new,
);

final proEntitlementStatusProvider = Provider<ProEntitlementSnapshot>((ref) {
  final accessAsync = ref.watch(proAccessProvider);
  ref.watch(_proStatusRevisionProvider);
  final tracked = ref.read(proAccessProvider.notifier).ownershipSnapshot;
  if (!accessAsync.hasValue) {
    return tracked;
  }
  final hasAccess = accessAsync.value!;
  if (tracked.hasProAccess != hasAccess) {
    return ProEntitlementSnapshot(
      status: hasAccess
          ? ProOwnershipStatus.active
          : ProOwnershipStatus.unknown,
      hasProAccess: hasAccess,
      productId: hasAccess ? zenitProMonthlyProductId : null,
    );
  }
  return tracked;
});

final allProProductsProvider = FutureProvider<List<ProductDetails>>((
  ref,
) async {
  return ref.read(proAccessProvider.notifier).getAllProProducts();
});

final storeAvailabilityProvider = FutureProvider<bool>((ref) async {
  return ref.read(proAccessProvider.notifier).isStoreAvailable();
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
  static const _playHistoryKey = 'entitlement_had_play_pro_history';
  static const _debugProEnabled =
      kDebugMode && bool.fromEnvironment('ZENIT_DEBUG_PRO');

  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  Future<void>? _ownershipRefresh;
  bool _storeHasPro = false;
  bool _hadConfirmedPlayOwnership = false;
  bool _hasPendingPlayPro = false;
  bool _hasVerifiedPlayQuery = false;
  bool _buildCompleted = false;
  bool? _isStoreAvailable;
  DateTime? _lastCheckedAt;
  String? _lastStoreError;
  bool _launchingPurchase = false;
  bool? _testingOverride;

  ProStoreBackend get _store => ref.read(proStoreBackendProvider);

  bool get _hasPro =>
      (kDebugMode ? _testingOverride : null) ??
      (_debugProEnabled || _storeHasPro);

  ProEntitlementSnapshot get ownershipSnapshot {
    if (kDebugMode && _testingOverride != null) {
      final simulatedPro = _testingOverride!;
      return ProEntitlementSnapshot(
        status: simulatedPro
            ? ProOwnershipStatus.devSimulated
            : ProOwnershipStatus.free,
        hasProAccess: simulatedPro,
        productId: simulatedPro ? zenitProMonthlyProductId : null,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
        message: simulatedPro
            ? 'Simulated Pro active for local testing.'
            : 'Simulated Free plan active for local testing.',
      );
    }

    if (_debugProEnabled) {
      return ProEntitlementSnapshot(
        status: ProOwnershipStatus.devSimulated,
        hasProAccess: true,
        productId: zenitProMonthlyProductId,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
        message: 'Debug Pro build flag enabled.',
      );
    }

    if (_hasPendingPlayPro && !_storeHasPro) {
      return ProEntitlementSnapshot(
        status: ProOwnershipStatus.pending,
        hasProAccess: false,
        productId: zenitProMonthlyProductId,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
        message: 'Your payment is pending confirmation in Google Play.',
      );
    }

    if (_lastStoreError != null) {
      return ProEntitlementSnapshot(
        status: ProOwnershipStatus.offline,
        hasProAccess: _storeHasPro,
        productId: _storeHasPro ? zenitProMonthlyProductId : null,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
        message: _storeHasPro
            ? 'Could not reach Google Play. Showing last verified active status.'
            : 'Could not verify membership right now. Check your connection and refresh.',
      );
    }

    if (_storeHasPro) {
      return ProEntitlementSnapshot(
        status: ProOwnershipStatus.active,
        hasProAccess: true,
        productId: zenitProMonthlyProductId,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
      );
    }

    if (_store.isAndroid) {
      if (!_hasVerifiedPlayQuery) {
        return ProEntitlementSnapshot(
          status: ProOwnershipStatus.unknown,
          hasProAccess: false,
          isStoreAvailable: _isStoreAvailable,
          lastCheckedAt: _lastCheckedAt,
          message: 'Membership status has not been verified yet.',
        );
      }
      if (_hadConfirmedPlayOwnership) {
        return ProEntitlementSnapshot(
          status: ProOwnershipStatus.expired,
          hasProAccess: false,
          productId: zenitProMonthlyProductId,
          isStoreAvailable: _isStoreAvailable,
          lastCheckedAt: _lastCheckedAt,
          message:
              'Your subscription has ended. All local records remain preserved on this device.',
        );
      }
      return ProEntitlementSnapshot(
        status: ProOwnershipStatus.free,
        hasProAccess: false,
        isStoreAvailable: _isStoreAvailable,
        lastCheckedAt: _lastCheckedAt,
      );
    }

    return ProEntitlementSnapshot(
      status: _buildCompleted
          ? ProOwnershipStatus.free
          : ProOwnershipStatus.unknown,
      hasProAccess: false,
      isStoreAvailable: _isStoreAvailable,
      lastCheckedAt: _lastCheckedAt,
    );
  }

  @override
  Future<bool> build() async {
    ref.onDispose(() {
      _purchaseSubscription?.cancel();
      _purchaseSubscription = null;
    });
    _hadConfirmedPlayOwnership =
        await SecureStorageHelper.getBool(_playHistoryKey) ?? false;
    // The legacy shared flag could contain a simulated or expired purchase.
    _storeHasPro =
        _store.isIOS &&
        (await SecureStorageHelper.getBool(_iosProKey) ?? false);
    _buildCompleted = true;
    return _hasPro;
  }

  Future<bool> isStoreAvailable() async {
    try {
      final available = await _store.isAvailable();
      _isStoreAvailable = available;
      return available;
    } catch (_) {
      _isStoreAvailable = false;
      return false;
    }
  }

  Future<List<ProductDetails>> getAllProProducts() async {
    final available = await isStoreAvailable();
    if (!available) return const [];

    _startPurchaseListener();

    ProductDetailsResponse response;
    try {
      response = await _store.queryProductDetails({zenitProMonthlyProductId});
    } catch (_) {
      return const [];
    }

    if (response.error != null || response.productDetails.isEmpty) {
      return const [];
    }

    return selectZenitProProducts(
      response.productDetails,
      isAndroid: _store.isAndroid,
    );
  }

  Future<void> buyPro(ProductDetails product) async {
    if (_launchingPurchase) {
      throw StateError('A purchase is already opening.');
    }
    if (product.id != zenitProMonthlyProductId ||
        (_store.isAndroid &&
            (product is! GooglePlayProductDetails ||
                !_isRegularPlayMonthlyOffer(product)))) {
      throw StateError('This plan is not available. Refresh and try again.');
    }
    _launchingPurchase = true;
    try {
      if (!await isStoreAvailable()) {
        _lastStoreError = 'Store is not available on this device.';
        _publishAccess();
        throw StateError('Store is not available on this device.');
      }
      _startPurchaseListener();
      if (_store.isAndroid) {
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
      final started = await _store.buySubscription(product);
      if (!started) {
        throw StateError(
          'The store did not open checkout. Refresh and try again.',
        );
      }
    } finally {
      _launchingPurchase = false;
    }
  }

  Future<void> restorePurchases() async {
    final available = await isStoreAvailable();
    if (!available) {
      _lastCheckedAt = DateTime.now();
      _lastStoreError = 'Store is not available on this device.';
      _publishAccess();
      throw StateError('Store is not available on this device.');
    }
    _startPurchaseListener();
    if (_store.isAndroid) {
      await _refreshPlayOwnership();
    } else {
      await _store.restorePurchases();
      _lastCheckedAt = DateTime.now();
      _lastStoreError = null;
      _publishAccess();
    }
  }

  Future<ProEntitlementSnapshot> refreshStatus() async {
    try {
      await restorePurchases();
    } catch (error) {
      debugPrint('Pro ownership refresh failed: $error');
    }
    return ownershipSnapshot;
  }

  Future<void> reconcileEntitlement() async {
    await refreshStatus();
  }

  Future<bool> openSubscriptionManagement() {
    return _store.openSubscriptionManagement(zenitProMonthlyProductId);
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
    try {
      final result = await _store.queryPlayOwnership();
      if (result.errorMessage != null) {
        _lastCheckedAt = DateTime.now();
        _lastStoreError = result.errorMessage;
        _publishAccess();
        throw StateError(result.errorMessage!);
      }
      _hasVerifiedPlayQuery = true;
      _lastCheckedAt = DateTime.now();
      _lastStoreError = null;
      _hasPendingPlayPro = result.hasPendingPro;
      _storeHasPro = result.ownedPurchases.isNotEmpty;
      if (_storeHasPro && !_hadConfirmedPlayOwnership) {
        _hadConfirmedPlayOwnership = true;
        await SecureStorageHelper.setBool(_playHistoryKey, true);
      }
      _publishAccess();
      for (final purchase in result.ownedPurchases) {
        if (purchase.pendingCompletePurchase) {
          await _store.completePurchase(purchase);
        }
      }
    } catch (error) {
      if (_lastStoreError == null) {
        _lastCheckedAt = DateTime.now();
        _lastStoreError = '$error';
        _publishAccess();
      }
      rethrow;
    }
  }

  // ── Centralized Point 14 feature gates ──────────────────────────────────────

  ProGateDecision ambientViewDecision() => _resolveEntitlementFailClosed();

  ProGateDecision widgetsDecision() => _resolveEntitlementFailClosed();

  ProGateDecision advancedPromptsDecision() => _resolveEntitlementFailClosed();

  ProGateDecision journalInsightsDecision() => _resolveEntitlementFailClosed();

  ProGateDecision reviewPeriodComparisonDecision() =>
      _resolveEntitlementFailClosed();

  /// Basic task and habit reminders are included for everyone (Point 14).
  ProGateDecision reminderDecision() => const ProGateDecision(allowed: true);

  ProGateDecision habitCreationDecision(int existingHabitCount) {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message:
            'Membership status is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    if (existingHabitCount >= zenitFreeHabitLimit) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.freeLimitReached,
        message:
            'The free plan allows up to $zenitFreeHabitLimit active habits. ZENiT Pro removes this limit.',
      );
    }
    return const ProGateDecision(allowed: true);
  }

  ProGateDecision taskCreationDecision(int activeTaskCount) {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message:
            'Membership status is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    if (activeTaskCount >= zenitFreeActiveTaskLimit) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.freeLimitReached,
        message:
            'The free plan allows up to $zenitFreeActiveTaskLimit active tasks. ZENiT Pro removes this limit.',
      );
    }
    return const ProGateDecision(allowed: true);
  }

  Future<void> enforceHabitCreationLimit(int existingHabitCount) async {
    final decision = habitCreationDecision(existingHabitCount);
    if (!decision.allowed) {
      throw ProFeatureLimitException(
        decision.message ?? 'Membership status is unavailable right now.',
      );
    }
  }

  Future<void> enforceTaskCreationLimit(int activeTaskCount) async {
    final decision = taskCreationDecision(activeTaskCount);
    if (!decision.allowed) {
      throw ProFeatureLimitException(
        decision.message ?? 'Membership status is unavailable right now.',
      );
    }
  }

  // ── Purchase stream handling ────────────────────────────────────────────────

  void _startPurchaseListener() {
    if (_purchaseSubscription != null) return;
    _purchaseSubscription = _store.purchaseStream.listen(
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
      final hasPending = purchases.any(
        (purchase) =>
            _proProductIds.contains(purchase.productID) &&
            purchase.status == PurchaseStatus.pending,
      );
      if (hasPending) {
        _hasPendingPlayPro = true;
        _publishAccess();
      }

      final completed = purchases.where(_isCompletedProPurchase);
      if (completed.isEmpty) return;
      if (_store.isAndroid) {
        // An earlier query may have started before the purchase completed.
        await _ownershipRefresh?.then<void>((_) {}, onError: (Object _) {});
        await _refreshPlayOwnership();
        return;
      }
      await future;
      await SecureStorageHelper.setBool(_iosProKey, true);
      _storeHasPro = true;
      _hasPendingPlayPro = false;
      _lastCheckedAt = DateTime.now();
      _lastStoreError = null;
      _publishAccess();
      for (final purchase in completed) {
        if (purchase.pendingCompletePurchase) {
          await _store.completePurchase(purchase);
        }
      }
    } catch (error) {
      debugPrint('Could not process Pro purchases: $error');
    }
  }

  // ── Debug-only testing helpers ──────────────────────────────────────────────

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
    if (!ref.mounted) return;
    if (state.value != hasPro) {
      state = AsyncData(hasPro);
    }
    ref.read(_proStatusRevisionProvider.notifier).bump();
  }

  Future<void> toggleProForTesting() async {
    final current = state.value ?? false;
    await setProForTesting(!current);
  }

  ProGateDecision _resolveEntitlementFailClosed() {
    if (!state.hasValue) {
      return const ProGateDecision(
        allowed: false,
        reason: ProGateReason.entitlementUnavailable,
        message:
            'Membership status is unavailable right now. Please try again.',
      );
    }
    if (state.value!) return const ProGateDecision(allowed: true);
    return const ProGateDecision(
      allowed: false,
      reason: ProGateReason.noProEntitlement,
    );
  }
}
