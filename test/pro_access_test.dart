import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';

class _FakeStoreBackend implements ProStoreBackend {
  final _streamController = StreamController<List<PurchaseDetails>>.broadcast();
  bool available = true;
  PlayOwnershipResult nextOwnershipResult = const PlayOwnershipResult(
    ownedPurchases: [],
    hasPendingPro: false,
  );
  int completedCount = 0;

  @override
  bool get isAndroid => true;

  @override
  bool get isIOS => false;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _streamController.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: const [], notFoundIDs: const []);

  @override
  Future<bool> buySubscription(ProductDetails product) async => true;

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<PlayOwnershipResult> queryPlayOwnership() async => nextOwnershipResult;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completedCount++;
  }

  @override
  Future<bool> openSubscriptionManagement(String productId) async => true;

  void dispose() => _streamController.close();
}

PurchaseDetails _playPurchase(PurchaseStatus status) => PurchaseDetails(
  productID: zenitProMonthlyProductId,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: '',
    source: 'google_play',
  ),
  transactionDate: null,
  status: status,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'legacy and simulated unlocks cannot become store entitlement',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'entitlement_pro_unlocked': 'true',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final access = container.read(proAccessProvider.notifier);
      final devMode = container.read(devModeProvider.notifier);

      expect(await container.read(proAccessProvider.future), isFalse);
      expect(await container.read(devModeProvider.future), isFalse);
      await access.setProForTesting(true);
      expect(container.read(proAccessProvider).value, isFalse);

      await devMode.setDevMode(true);
      await access.setProForTesting(true);
      expect(container.read(proAccessProvider).value, isTrue);
      expect(
        container.read(proEntitlementStatusProvider).status,
        ProOwnershipStatus.devSimulated,
      );

      final nextSession = ProviderContainer();
      addTearDown(nextSession.dispose);
      expect(await nextSession.read(proAccessProvider.future), isFalse);

      await devMode.setDevMode(false);
      expect(container.read(proAccessProvider).value, isFalse);
    },
  );

  test(
    'centralized Point 14 limits and gates enforce 15 tasks, 5 habits, and free reminders',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = _FakeStoreBackend();
      addTearDown(store.dispose);
      final container = ProviderContainer(
        overrides: [proStoreBackendProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final access = container.read(proAccessProvider.notifier);
      // Even before entitlement finishes loading, basic reminders are free.
      expect(access.reminderDecision().allowed, isTrue);
      expect(access.widgetsDecision().allowed, isFalse);
      expect(access.ambientViewDecision().allowed, isFalse);
      expect(access.advancedPromptsDecision().allowed, isFalse);
      expect(access.journalInsightsDecision().allowed, isFalse);
      expect(access.reviewPeriodComparisonDecision().allowed, isFalse);

      expect(await container.read(proAccessProvider.future), isFalse);
      expect(zenitFreeActiveTaskLimit, 15);
      expect(zenitFreeHabitLimit, 5);

      expect(access.taskCreationDecision(14).allowed, isTrue);
      final taskBlocked = access.taskCreationDecision(15);
      expect(taskBlocked.allowed, isFalse);
      expect(taskBlocked.reason, ProGateReason.freeLimitReached);
      expect(taskBlocked.message, contains('15 active tasks'));

      expect(access.habitCreationDecision(4).allowed, isTrue);
      final habitBlocked = access.habitCreationDecision(5);
      expect(habitBlocked.allowed, isFalse);
      expect(habitBlocked.reason, ProGateReason.freeLimitReached);
      expect(habitBlocked.message, contains('5 active habits'));

      // Active Pro unlocks all centralized gates.
      store.nextOwnershipResult = PlayOwnershipResult(
        ownedPurchases: [_playPurchase(PurchaseStatus.purchased)],
        hasPendingPro: false,
      );
      await access.refreshStatus();
      expect(access.widgetsDecision().allowed, isTrue);
      expect(access.ambientViewDecision().allowed, isTrue);
      expect(access.advancedPromptsDecision().allowed, isTrue);
      expect(access.journalInsightsDecision().allowed, isTrue);
      expect(access.reviewPeriodComparisonDecision().allowed, isTrue);
      expect(access.taskCreationDecision(25).allowed, isTrue);
      expect(access.habitCreationDecision(12).allowed, isTrue);
    },
  );

  test(
    'ownership distinguishes unknown, free, pending, active, offline, expired, and resubscribed',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final store = _FakeStoreBackend();
      addTearDown(store.dispose);
      final container = ProviderContainer(
        overrides: [proStoreBackendProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final access = container.read(proAccessProvider.notifier);
      await container.read(proAccessProvider.future);
      expect(
        container.read(proEntitlementStatusProvider).status,
        ProOwnershipStatus.unknown,
      );

      // Offline before ever verifying stays offline/unverified with no false purchase.
      store.available = false;
      var snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.offline);
      expect(snap.hasProAccess, isFalse);

      // Verified empty Play query transitions to free.
      store.available = true;
      store.nextOwnershipResult = const PlayOwnershipResult(
        ownedPurchases: [],
        hasPendingPro: false,
      );
      snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.free);
      expect(snap.hasProAccess, isFalse);

      // Pending payment does not grant Pro access.
      store.nextOwnershipResult = const PlayOwnershipResult(
        ownedPurchases: [],
        hasPendingPro: true,
      );
      snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.pending);
      expect(snap.hasProAccess, isFalse);

      // Completed purchase activates Pro and unlocks gates.
      store.nextOwnershipResult = PlayOwnershipResult(
        ownedPurchases: [_playPurchase(PurchaseStatus.purchased)],
        hasPendingPro: false,
      );
      snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.active);
      expect(snap.hasProAccess, isTrue);
      expect(snap.isSubscriber, isTrue);

      // Transient Play error keeps last verified active status (no false revocation).
      store.nextOwnershipResult = const PlayOwnershipResult(
        ownedPurchases: [],
        hasPendingPro: false,
        errorMessage: 'Network unavailable',
      );
      snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.offline);
      expect(snap.hasProAccess, isTrue);
      expect(snap.isSubscriber, isTrue);

      // Confirmed empty query after prior ownership transitions to expired and locks gates.
      store.nextOwnershipResult = const PlayOwnershipResult(
        ownedPurchases: [],
        hasPendingPro: false,
      );
      snap = await access.refreshStatus();
      expect(snap.status, ProOwnershipStatus.expired);
      expect(snap.hasProAccess, isFalse);
      expect(access.widgetsDecision().allowed, isFalse);
      expect(access.ambientViewDecision().allowed, isFalse);

      // Next app session remembers history only to classify expiry — never grants access.
      final nextContainer = ProviderContainer(
        overrides: [proStoreBackendProvider.overrideWithValue(store)],
      );
      addTearDown(nextContainer.dispose);
      expect(await nextContainer.read(proAccessProvider.future), isFalse);
      final nextSnap = await nextContainer
          .read(proAccessProvider.notifier)
          .refreshStatus();
      expect(nextSnap.status, ProOwnershipStatus.expired);
      expect(nextSnap.hasProAccess, isFalse);

      // Valid resubscription restores access cleanly.
      store.nextOwnershipResult = PlayOwnershipResult(
        ownedPurchases: [_playPurchase(PurchaseStatus.restored)],
        hasPendingPro: false,
      );
      final resub = await nextContainer
          .read(proAccessProvider.notifier)
          .refreshStatus();
      expect(resub.status, ProOwnershipStatus.active);
      expect(resub.hasProAccess, isTrue);
      expect(
        nextContainer
            .read(proAccessProvider.notifier)
            .widgetsDecision()
            .allowed,
        isTrue,
      );
    },
  );
}
