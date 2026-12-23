import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/providers/pro_access_provider.dart';
import '../../../shared/utils/legal_copy.dart';
import '../../more/widgets/more_sheets.dart' show showInfoDialog;

class ProView extends ConsumerStatefulWidget {
  const ProView({super.key});

  @override
  ConsumerState<ProView> createState() => _ProViewState();
}

class _ProViewState extends ConsumerState<ProView> {
  bool _buying = false;
  bool _restoring = false;
  bool _refreshing = false;

  bool get _busy => _buying || _restoring || _refreshing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final snapshot = ref.watch(proEntitlementStatusProvider);
    final productsState = ref.watch(allProProductsProvider);
    final storeAvailabilityState = ref.watch(storeAvailabilityProvider);
    final isDevMode = kDebugMode && (ref.watch(devModeProvider).value ?? false);

    final isSubscriber = snapshot.isSubscriber;
    final isPending = snapshot.status == ProOwnershipStatus.pending;
    final isExpired = snapshot.status == ProOwnershipStatus.expired;
    final storeUnavailable =
        storeAvailabilityState.hasValue && !storeAvailabilityState.value!;
    final monthlyProduct = productsState.value?.firstOrNull;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
        children: [
          if (!isSubscriber && !isPending) ...[
            Semantics(
              header: true,
              child: Text(
                isExpired ? 'Resubscribe to ZENiT Pro' : 'ZENiT Pro · Monthly',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Optional upgrade. Your data stays private, ad-free, and offline-first on every plan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (snapshot.status != ProOwnershipStatus.free) ...[
            _StatusCard(snapshot: snapshot),
            const SizedBox(height: 16),
          ],

          if (isDevMode) ...[
            _DevSimulatorCard(
              isPro: snapshot.hasProAccess,
              onToggle: () async {
                final next = !snapshot.hasProAccess;
                await ref
                    .read(proAccessProvider.notifier)
                    .toggleProForTesting();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      next
                          ? 'Pro enabled for this test.'
                          : 'Pro disabled. Free limits are active.',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
          ],

          // ── Accurate Point 14 benefits ──────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      isSubscriber ? 'Your Pro benefits' : 'Included with Pro',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _FeatureLine(
                    icon: Icons.all_inclusive,
                    text:
                        'Unlimited active tasks and habits (Free includes $zenitFreeActiveTaskLimit active tasks and $zenitFreeHabitLimit habits)',
                  ),
                  const SizedBox(height: 10),
                  const _FeatureLine(
                    icon: Icons.insights_outlined,
                    text:
                        '7-day and 30-day Daily Review comparisons and pattern insights',
                  ),
                  const SizedBox(height: 10),
                  const _FeatureLine(
                    icon: Icons.fullscreen_rounded,
                    text: 'Ambient Focus View',
                  ),
                  const SizedBox(height: 10),
                  const _FeatureLine(
                    icon: Icons.auto_stories_outlined,
                    text:
                        'Journal mood trends, heatmap, activity comparisons, advanced prompts, and monthly reports',
                  ),
                  const SizedBox(height: 10),
                  const _FeatureLine(
                    icon: Icons.widgets_outlined,
                    text: 'Functional Focus and Tasks home-screen widgets',
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Basic task and habit reminders, drafts, privacy lock, themes, and JSON backups are free for everyone.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ── Purchase flow (non-subscribers, non-pending only) ───────────────
          if (!isSubscriber && !isPending) ...[
            if (storeUnavailable)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Google Play billing is unavailable right now. Refresh when connected.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              productsState.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, __) => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Could not load Google Play pricing.'),
                  ),
                ),
                data: (products) {
                  final product = products.firstOrNull;
                  if (product == null) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'ZENiT Pro monthly pricing is unavailable right now. Refresh to try again.',
                        ),
                      ),
                    );
                  }
                  return _MonthlyPlanCard(product: product);
                },
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: monthlyProduct == null || _busy || storeUnavailable
                    ? null
                    : () => _buyMonthly(context, monthlyProduct),
                icon: _buying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.workspace_premium_outlined),
                label: Text(
                  _buying
                      ? 'Opening Play Store…'
                      : (monthlyProduct != null
                            ? 'Subscribe · ${monthlyProduct.price}/month'
                            : 'Subscribe'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              monthlyProduct != null
                  ? 'Billed at ${monthlyProduct.price} per month through Google Play. Renews automatically until canceled in Google Play before the next billing date.'
                  : 'Billed monthly through Google Play at the localized price shown at checkout. Renews automatically until canceled before the next billing date.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Cancel anytime in Google Play → Payments & subscriptions → Subscriptions. Canceling keeps access through the paid period.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => showInfoDialog(
                    context,
                    title: zenitPrivacyAndTermsTitle,
                    body: zenitPrivacyAndTermsBody,
                  ),
                  child: const Text('Privacy policy'),
                ),
                TextButton(
                  onPressed: () => showInfoDialog(
                    context,
                    title: zenitPrivacyAndTermsTitle,
                    body: zenitPrivacyAndTermsBody,
                  ),
                  child: const Text('Terms'),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else ...[
            Text(
              'Canceling in Google Play keeps ZENiT Pro active until the end of your current paid period. Your local records, privacy lock, and preferences stay on this device even if Pro ends.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
          ],

          // ── Membership management & recovery actions ────────────────────────
          if (isSubscriber || isPending || isExpired) ...[
            SizedBox(
              width: double.infinity,
              child: isSubscriber
                  ? FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _manageSubscription(context),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Manage subscription'),
                    )
                  : OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _manageSubscription(context),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Manage subscription'),
                    ),
            ),
            const SizedBox(height: 10),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy || storeUnavailable
                  ? null
                  : () => _restorePurchases(context),
              icon: _restoring
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.restore),
              label: Text(_restoring ? 'Restoring…' : 'Restore purchases'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _refreshStatus(context),
              icon: _refreshing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_refreshing ? 'Refreshing…' : 'Refresh status'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _buyMonthly(BuildContext context, ProductDetails product) async {
    if (_busy) return;
    setState(() => _buying = true);
    try {
      await ref.read(proAccessProvider.notifier).buyPro(product);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Purchase flow started.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  Future<void> _restorePurchases(BuildContext context) async {
    if (_busy) return;
    setState(() => _restoring = true);
    try {
      await ref.read(proAccessProvider.notifier).restorePurchases();
      if (!context.mounted) return;
      final snapshot = ref.read(proEntitlementStatusProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            snapshot.hasProAccess
                ? 'ZENiT Pro is active on this account.'
                : 'No active subscription found on this account.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _refreshStatus(BuildContext context) async {
    if (_busy) return;
    setState(() => _refreshing = true);
    try {
      ref.invalidate(storeAvailabilityProvider);
      ref.invalidate(allProProductsProvider);
      final snapshot = await ref
          .read(proAccessProvider.notifier)
          .refreshStatus();
      if (!context.mounted) return;
      final message = switch (snapshot.status) {
        ProOwnershipStatus.active => 'Membership verified: ZENiT Pro active.',
        ProOwnershipStatus.devSimulated => 'Simulated Pro mode is active.',
        ProOwnershipStatus.pending =>
          'Payment is still pending confirmation in Google Play.',
        ProOwnershipStatus.expired =>
          'Subscription ended. All local records remain preserved.',
        ProOwnershipStatus.offline =>
          snapshot.message ?? 'Could not reach Google Play right now.',
        ProOwnershipStatus.unknown =>
          'Membership status could not be verified.',
        ProOwnershipStatus.free => 'Free plan is active.',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _manageSubscription(BuildContext context) async {
    final opened = await ref
        .read(proAccessProvider.notifier)
        .openSubscriptionManagement();
    if (!context.mounted || opened) return;
    showInfoDialog(
      context,
      title: 'Manage subscription',
      body:
          'Open Google Play Store → tap your profile icon → Payments & subscriptions → Subscriptions → ZENiT.',
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.snapshot});

  final ProEntitlementSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, title, detail) = switch (snapshot.status) {
      ProOwnershipStatus.active => (
        Icons.verified_outlined,
        'ZENiT Pro · Monthly',
        'Active. Billing and renewal dates are shown in Google Play.',
      ),
      ProOwnershipStatus.devSimulated => (
        Icons.developer_mode_outlined,
        'ZENiT Pro · Simulated',
        snapshot.message ?? 'Simulated Pro is active for local testing.',
      ),
      ProOwnershipStatus.pending => (
        Icons.schedule_outlined,
        'Payment pending',
        snapshot.message ??
            'Your payment is pending confirmation in Google Play.',
      ),
      ProOwnershipStatus.expired => (
        Icons.history_toggle_off,
        'Subscription expired',
        snapshot.message ??
            'Your subscription ended. All local records remain preserved on this device.',
      ),
      ProOwnershipStatus.offline => (
        Icons.cloud_off_outlined,
        snapshot.hasProAccess
            ? 'ZENiT Pro · Offline'
            : 'Could not verify status',
        snapshot.message ??
            'Could not reach Google Play. Check your connection and refresh.',
      ),
      ProOwnershipStatus.unknown => (
        Icons.help_outline,
        'Status unverified',
        snapshot.message ??
            'Membership status has not been verified yet. Refresh to check Google Play.',
      ),
      ProOwnershipStatus.free => (
        Icons.info_outline,
        'Free plan',
        'All core offline features are available.',
      ),
    };

    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyPlanCard extends StatelessWidget {
  const _MonthlyPlanCard({required this.product});

  final ProductDetails product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Billed every month · Auto-renews',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              product.price,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DevSimulatorCard extends StatelessWidget {
  const _DevSimulatorCard({required this.isPro, required this.onToggle});

  final bool isPro;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.primary.withAlpha(100)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.developer_mode,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Developer mode',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isPro
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isPro ? 'Pro active' : 'Free tier',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isPro
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isPro
                  ? 'Simulated Pro is enabled for local testing.'
                  : 'Free testing limits: $zenitFreeHabitLimit active habits, $zenitFreeActiveTaskLimit active tasks, and Pro-only Ambient View, widgets, and insights.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: onToggle,
                icon: Icon(
                  isPro ? Icons.lock_outline : Icons.workspace_premium_outlined,
                  size: 18,
                ),
                label: Text(
                  isPro ? 'Simulate free plan' : 'Simulate Pro for testing',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  const _FeatureLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}
