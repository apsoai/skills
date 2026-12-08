---
description: "Add Stripe-compatible plans, subscriptions, invoices, payment methods, and usage tracking to an Apso schema."
---

Use the `billing-subscription` skill to add subscription billing entities to the current `.apsorc` schema:

$ARGUMENTS

Follow these rules:
1. Add clean, normalized entities for plans, prices, subscriptions, invoices, invoice line items, payment methods, and usage records (using integer minor units for money, never floats).
2. Scope all tenant billing entities cleanly with `scopeBy` and index all foreign keys and Stripe external IDs.
3. Preserve idempotency for webhook processing and explain where custom Stripe webhook handlers belong in `extensions/`.
