import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:zenit/core/providers/pro_access_provider.dart';
import 'package:zenit/core/theme/app_theme.dart';
import 'package:zenit/features/habit_tracker/models/habit.dart';
import 'package:zenit/features/habit_tracker/widgets/add_habit_dialog.dart';
import 'package:zenit/features/habit_tracker/widgets/edit_habit_sheet.dart';
import 'package:zenit/features/more/views/more_view.dart';
import 'package:zenit/features/pro/views/pro_view.dart';
import 'package:zenit/features/todo/models/task_model.dart';
import 'package:zenit/features/todo/providers/todo_provider.dart';
import 'package:zenit/features/todo/widgets/task_detail_dialog.dart';

class _FreeAccess extends ProAccessNotifier {
  @override
  Future<bool> build() async => false;
}

class _Projects extends ProjectNotifier {
  @override
  Future<List<Project>> build() async => [];
}

class _StubStore implements ProStoreBackend {
  final _controller = StreamController<List<PurchaseDetails>>.broadcast();
  bool available = true;
  PlayOwnershipResult result = const PlayOwnershipResult(
    ownedPurchases: [],
    hasPendingPro: false,
  );
  List<ProductDetails> products = [
    ProductDetails(
      id: zenitProMonthlyProductId,
      title: 'ZENiT Pro Monthly',
      description: 'Monthly subscription',
      price: '₹99',
      rawPrice: 99,
      currencyCode: 'INR',
    ),
  ];

  @override
  bool get isAndroid => false;

  @override
  bool get isIOS => false;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _controller.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: products, notFoundIDs: const []);

  @override
  Future<bool> buySubscription(ProductDetails product) async => true;

  @override
  Future<void> restorePurchases() async {}

  @override
  Future<PlayOwnershipResult> queryPlayOwnership() async => result;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {}

  @override
  Future<bool> openSubscriptionManagement(String productId) async => false;

  void dispose() => _controller.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Free plan allows toggling task and habit reminders directly', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          proAccessProvider.overrideWith(_FreeAccess.new),
          projectListProvider.overrideWith(_Projects.new),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumLight,
          home: Scaffold(body: const AddHabitDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.workspace_premium), findsNothing);
    final habitSwitch = find.byType(Switch);
    expect(tester.widget<Switch>(habitSwitch).value, isFalse);
    await tester.tap(habitSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(habitSwitch).value, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          proAccessProvider.overrideWith(_FreeAccess.new),
          projectListProvider.overrideWith(_Projects.new),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: Scaffold(
            body: EditHabitSheet(
              habit: Habit(
                id: 1,
                title: 'Walk',
                createdAt: DateTime(2026, 5, 1),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.workspace_premium), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          proAccessProvider.overrideWith(_FreeAccess.new),
          projectListProvider.overrideWith(_Projects.new),
        ],
        child: MaterialApp(
          theme: AppTheme.premiumDark,
          home: Scaffold(
            body: TaskDetailDialog(
              task: Task(
                id: 2,
                title: 'Pay bill',
                dueDate: DateTime(2026, 6, 1, 9, 0),
                createdAt: DateTime(2026, 5, 1),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.workspace_premium), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('MoreView renders distinct Point 14 membership card states', (
    tester,
  ) async {
    Future<void> pumpStatus(ProEntitlementSnapshot snapshot) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proEntitlementStatusProvider.overrideWithValue(snapshot),
            proAccessProvider.overrideWith(_FreeAccess.new),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: const MoreView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpStatus(
      const ProEntitlementSnapshot(
        status: ProOwnershipStatus.free,
        hasProAccess: false,
      ),
    );
    expect(find.text('Explore Pro'), findsOneWidget);

    await pumpStatus(
      const ProEntitlementSnapshot(
        status: ProOwnershipStatus.active,
        hasProAccess: true,
        productId: zenitProMonthlyProductId,
      ),
    );
    expect(find.text('ZENiT Pro'), findsOneWidget);
    expect(find.textContaining('Manage subscription'), findsOneWidget);

    await pumpStatus(
      const ProEntitlementSnapshot(
        status: ProOwnershipStatus.pending,
        hasProAccess: false,
        productId: zenitProMonthlyProductId,
      ),
    );
    expect(find.text('Payment pending'), findsOneWidget);

    await pumpStatus(
      const ProEntitlementSnapshot(
        status: ProOwnershipStatus.expired,
        hasProAccess: false,
        productId: zenitProMonthlyProductId,
      ),
    );
    expect(find.text('Subscription expired'), findsOneWidget);

    await pumpStatus(
      const ProEntitlementSnapshot(
        status: ProOwnershipStatus.offline,
        hasProAccess: false,
      ),
    );
    expect(find.text('Explore Pro'), findsOneWidget);
    expect(find.textContaining('Offline'), findsOneWidget);
  });

  testWidgets(
    'ProView shows single monthly plan, disclosures, and no legacy plans or reminder lock on narrow screen',
    (tester) async {
      final store = _StubStore();
      addTearDown(store.dispose);

      tester.view.physicalSize = const Size(340, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proStoreBackendProvider.overrideWithValue(store),
            proEntitlementStatusProvider.overrideWithValue(
              const ProEntitlementSnapshot(
                status: ProOwnershipStatus.free,
                hasProAccess: false,
                isStoreAvailable: true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumLight,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const ProView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ZENiT Pro · Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsNothing);
      expect(find.text('Lifetime'), findsNothing);
      expect(find.text('Task, habit, and journal reminders'), findsNothing);
      expect(find.textContaining('15 active tasks'), findsOneWidget);
      expect(find.textContaining('5 habits'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('₹99'),
        80,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('₹99'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Subscribe · ₹99/month'),
        80,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Subscribe · ₹99/month'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Refresh status'),
        80,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('Terms'), findsOneWidget);
      expect(find.text('Restore purchases'), findsOneWidget);
      expect(find.text('Refresh status'), findsOneWidget);

      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      expect(find.text('Privacy policy & terms'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ProView subscriber view hides upgrade prompts and exposes Manage subscription',
    (tester) async {
      final store = _StubStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            proStoreBackendProvider.overrideWithValue(store),
            proEntitlementStatusProvider.overrideWithValue(
              const ProEntitlementSnapshot(
                status: ProOwnershipStatus.active,
                hasProAccess: true,
                productId: zenitProMonthlyProductId,
                isStoreAvailable: true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.premiumDark,
            home: const ProView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Subscribe'), findsNothing);
      expect(find.textContaining('Subscribe ·'), findsNothing);
      expect(
        find.textContaining(
          'Billing and renewal dates are shown in Google Play',
        ),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('Manage subscription'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Manage subscription'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Refresh status'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Restore purchases'), findsOneWidget);
      expect(find.text('Refresh status'), findsOneWidget);
    },
  );

  testWidgets(
    'ProView expired, pending, and offline states report honest status without data loss',
    (tester) async {
      final store = _StubStore();
      addTearDown(store.dispose);

      Future<void> pumpSnapshot(ProEntitlementSnapshot snapshot) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              proStoreBackendProvider.overrideWithValue(store),
              proEntitlementStatusProvider.overrideWithValue(snapshot),
            ],
            child: MaterialApp(
              theme: AppTheme.premiumDark,
              home: const ProView(),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpSnapshot(
        const ProEntitlementSnapshot(
          status: ProOwnershipStatus.expired,
          hasProAccess: false,
          productId: zenitProMonthlyProductId,
          isStoreAvailable: true,
        ),
      );
      expect(find.text('Resubscribe to ZENiT Pro'), findsOneWidget);
      expect(find.text('Subscription expired'), findsOneWidget);
      expect(find.textContaining('preserved on this device'), findsOneWidget);

      await pumpSnapshot(
        const ProEntitlementSnapshot(
          status: ProOwnershipStatus.pending,
          hasProAccess: false,
          productId: zenitProMonthlyProductId,
          isStoreAvailable: true,
        ),
      );
      expect(find.text('Payment pending'), findsOneWidget);
      expect(find.textContaining('Subscribe'), findsNothing);

      await pumpSnapshot(
        const ProEntitlementSnapshot(
          status: ProOwnershipStatus.offline,
          hasProAccess: false,
          isStoreAvailable: false,
        ),
      );
      expect(find.text('Could not verify status'), findsOneWidget);
    },
  );
}
