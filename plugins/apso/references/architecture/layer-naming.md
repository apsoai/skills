# Layer Naming: autogen, domain, extensions

How an Apso service sorts hand-written code into layers, and how each layer names its files. The `custom-endpoints` skill carries the short form of this page. Read this page when a name or a location is in question.

## The layers

| Layer | What lives here | How to name it | Litmus test |
|---|---|---|---|
| `autogen/` | Entities, DTOs, `*.service.ts` CRUD providers, controllers and modules. Regenerated from `.apsorc` by `apso generate`. Never edited by hand. | Whatever the generator emits: `Project.entity.ts`, `Project.service.ts`, `Project.module.ts`. | Would `apso generate` recreate this file? Then change `.apsorc`, not the file. |
| `domain/` | Framework-free business logic and ports. A port is an interface, and its concrete adapter lives in `extensions/`. Imports nothing from `@nestjs/*` and uses no request or response object. Runs unchanged behind a CLI, a queue or a test. | By role, with the suffix `Connector`, `Router`, `Port`, `Policy` or `Gateway`. Never `Service`, except a cross-entity domain service. | Could this run without Nest/HTTP? If yes, it goes in `domain/`. Code that needs Nest or HTTP goes in `extensions/`. |
| `extensions/` | Nest adapters that wire the core to the API and survive regeneration: controllers, modules, guards, interceptors, filters, serializers and mappers, plus the `@Injectable()` providers they call. The concrete adapter for a `domain/` port goes here. | Nest suffixes: `.controller.ts`, `.service.ts`, `.module.ts`, `.guard.ts`. A port adapter keeps its port's role: `stripe-payment.connector.ts`. | Does it translate between Nest or HTTP and the layers below it? |

`apso generate` overwrites only `autogen/`. It preserves `extensions/` and `domain/`.

## Three meanings of "service"

Without a rule, "service" means three things in one codebase:

1. **Generated data service.** `src/autogen/Project/Project.service.ts`, the CRUD provider that `apso generate` writes from `.apsorc`.
2. **Domain service.** Hand-written business rules, such as "charge the card, then mark the invoice paid".
3. **Any NestJS provider.** A class marked `@Injectable()` and registered in a module.

A class called `PaymentService` could be any of the three. The rule: `*.service.ts` and the word "service" are reserved for NestJS `@Injectable()` providers (meanings 1 and 3). Domain code is named by its role. "Apso service" still means the deployed API as a whole.

## Role suffixes for domain/

| Suffix | Use it for | Example |
|---|---|---|
| `Connector` | A port to an outside system, such as Stripe or an email sender | `PaymentConnector` |
| `Gateway` | A port to your own data store or to the Apso API | `LedgerGateway` |
| `Router` | Code that picks which connector or policy handles a request | `FulfillmentRouter` |
| `Policy` | A pure rule, such as a refund window or a plan limit | `RefundPolicy` |
| `Port` | Any other interface that the domain depends on | `InvoicePort` |

### The cross-entity exception

A cross-entity domain service is allowed in `domain/` and may use the suffix `Service` when it coordinates several entities in one business operation. For example, `CheckoutService` in `src/domain/checkout.service.ts` reserves stock, prices the cart and creates the order. The path `domain/` tells it apart from a generated data service in `autogen/`. It still imports nothing from `@nestjs/*`. Prefer a role name when one is clearer, such as `PricingPolicy` for the price rules alone.

## Why the generator forces `*.service.ts` in the data layer

The TypeScript template follows the NestJS convention: one `@Injectable()` provider per entity, in `<Entity>.service.ts`, beside its controller and module. The generated module registers `ProjectService` by that name, and the generated controller injects it. `apso generate` writes these files again on every run, so a rename in `autogen/` does not last. The data layer therefore owns the `*.service.ts` name, and the other layers fit around it. Hand-written Nest providers in `extensions/` use the same suffix, because they are the same kind of object. Domain code uses role names, so a `domain/` file never collides with a generated `Payment.service.ts`.

## Worked example: payments

Wrong: one `PaymentService` that imports `@nestjs/common`, calls Stripe and writes rows. A test needs Nest to run it, and its name collides with the generated `Payment.service.ts`.

Right:

```typescript
// src/domain/payments/payment.connector.ts: the port
export interface PaymentConnector {
  charge(customerId: string, amountCents: number, idempotencyKey: string): Promise<{ chargeId: string }>;
}

// src/domain/payments/refund.policy.ts: a pure rule
export const canRefund = (paidAt: Date, now: Date) => now.getTime() - paidAt.getTime() < 30 * 86_400_000;
```

```typescript
// src/extensions/Payment/stripe-payment.connector.ts: the adapter
import { Injectable } from '@nestjs/common';
import Stripe from 'stripe';
import { PaymentConnector } from '../../domain/payments/payment.connector';

@Injectable()
export class StripePaymentConnector implements PaymentConnector {
  constructor(private readonly stripe: Stripe) {}

  async charge(customerId: string, amountCents: number, idempotencyKey: string) {
    const intent = await this.stripe.paymentIntents.create(
      { customer: customerId, amount: amountCents, currency: 'usd', confirm: true },
      { idempotencyKey },
    );
    return { chargeId: intent.id };
  }
}
```

A test passes a fake `PaymentConnector` to the domain code, and nothing needs Nest or HTTP. The generated `Payment.service.ts` keeps CRUD on the `Payment` table.
