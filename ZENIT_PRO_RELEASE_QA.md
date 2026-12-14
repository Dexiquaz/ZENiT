# ZENiT Pro: day-one Google Play check

**Gate:** Do not enable production until the three plans are visible with correct prices and a zero-charge purchase/restore passes on a Play-installed build. No Play Console changes or orders were performed by the code audit.

## Catalog and test setup
- Play application ID: `com.zenit.app`. Match the package in Play Console; use a version code higher than every previously uploaded artifact.
- `zenit_pro_monthly`: active monthly auto-renewing subscription base plan; `zenit_pro_yearly`: active yearly auto-renewing base plan; `zenit_pro_lifetime`: active one-time non-consumable buy option. Start with one regular base plan per SKU and no promotional, installment or prepaid offers; the app deliberately skips nonstandard and ambiguous rates. Enable India and intended launch countries, and verify prices and renewal terms in each.
- Add a separate licensed tester Google account in Play Console and opt it into the internal track. Install via Play using the intended testing account. Use dummy productivity data; do not uninstall over a live local-only database. For earlier testing, Google documents when a license tester can sideload a debug build with the matching package.
- In checkout, confirm the tester account, **Test card** and the explicit no-charge test notice. Cancel if a real payment method or actual charge is shown. Use fresh tester accounts per plan to avoid concurrent entitlements masking revocation. Do not enable “test with real payment methods” in Play Billing Lab.

## Matrix (record app version, SKU, country, time, result)
1. Free user opens Pro: all three tiles show regional storefront prices and the right period. Selecting a tile must not trigger a purchase; the explicit Get Pro button opens the matching Play sheet. Cancel the sheet and try the declining test card; no unlock, and retry is possible.
2. Buy each plan with the always-approves test card. Check the Play order is acknowledged (the test order must not auto-refund), Pro unlocks once, task/habit limits lift and a premium feature opens. Check relaunch and same-account restore on a separate clean test device. A fresh unrelated account must not get Pro.
3. On lifetime, use the slow approving/declining test cards: while pending, no unlock or duplicate checkout; on approval, relaunch or restore unlocks; on decline, remain free. Slow pending cards also apply to supported prepaid plans, not the day-one auto-renewing plans.
4. Use accelerated subscription test renewal/expiry, optionally Billing Lab for grace period/account hold. Cancel recurring renewal and check access survives only until paid expiry, then disappears after online refresh. Refund **and revoke** the lifetime test order in Play test tools and verify online refresh removes it. Never do this to a real user's order in QA.
5. Airplane mode with a device that has dummy content: use tasks, habits, journal and focus without checkout. Check what Play can resolve for a previously paid account after cold start and what the UI says when unavailable. This client-only integration has no server verification or independent offline license cache; disclose any paid-feature offline limitation actually observed.

Official references: [Play Billing test setup](https://developer.android.com/google/play/billing/test/setup), [one-time tests](https://developer.android.com/google/play/billing/test/one-time), [subscription tests](https://developer.android.com/google/play/billing/test/subscriptions), and [purchase verification guidance](https://developer.android.com/google/play/billing/integrate).
