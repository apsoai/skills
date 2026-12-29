---
name: custom-endpoints
category: api
description: Add custom business logic endpoints beyond generated CRUD, or replace a generated endpoint with a hand-written one, including report, dashboard and stats endpoints that run hand-written SQL. Extension controllers, services, middleware, and interceptors. Use before writing any SQL query for an Apso service. Also covers exposing routes to AI agents as MCP tools: `@McpTool` on a hand-written route and `mcp` on an entity. Triggers on "MCP tool", "agent-callable", "let agents call", "expose to agents", "add custom endpoint", "business logic", "custom API route", "extend the API", "add webhook", "replace generated endpoint", "override CRUD", "custom controller", "Stripe-shaped API", "reporting endpoint", "write the SQL", "aggregate query", "dashboard stats", "layer naming", "domain layer", "where does this code go".
---

# Custom Endpoints

Add business logic beyond generated CRUD. Nest adapters (controllers, modules and the providers they call) go in `src/extensions/`. Framework-free business logic and ports go in `src/domain/`. Both survive code regeneration.

## Calling the API

Use [api-client](../api-client/SKILL.md) for SDK calls to generated CRUD. Raw fetch to Apso is reserved for custom extension routes. For service-key calls, keep the provisioned key server-side and have browser apps call their authenticated backend proxy with authorization and tenant scope checks. Apso Cloud provisions service authentication. Do not manually configure `APSO_API_KEY` on the hosted service. Local and self-hosted configuration is separate. End-user Bearer authentication remains available where configured.

## How Extensions Work

Generated code lives in `src/autogen/`. Hand-written Nest adapters live in `src/extensions/`, and framework-free business logic and ports live in `src/domain/`. `apso generate` overwrites only `autogen/` and preserves `extensions/` and `domain/`.

```
src/
  autogen/           ← Overwritten on every generate (NEVER edit)
    Project/
      Project.entity.ts
      Project.service.ts
      Project.controller.ts
      Project.module.ts
  domain/            ← Your business logic and ports (safe to edit, no @nestjs imports)
    payments/
      payment.connector.ts    (port: an interface)
  extensions/        ← Your Nest adapters (safe to edit)
    Project/
      Project.controller.ts   (adds custom endpoints)
      Project.service.ts      (Nest provider the controller calls)
```

Register extension controllers and providers in a NestJS module. Import that module in the application module.

## Layers and Naming

An Apso service has three layers. Put each piece of code in the layer whose litmus test it passes. Read [Layer naming](../../references/architecture/layer-naming.md) for the reasons and a worked payments example.

| Layer | What lives here | How to name it | Litmus test |
|-------|-----------------|----------------|-------------|
| `autogen/` | Entities, DTOs, `*.service.ts` CRUD providers, controllers and modules. Regenerated from `.apsorc` by `apso generate`. Never edited by hand. | Whatever the generator emits: `Project.entity.ts`, `Project.service.ts`, `Project.module.ts`. | Would `apso generate` recreate this file? Then change `.apsorc`, not the file. |
| `domain/` | Framework-free business logic and ports. A port is an interface, and its concrete adapter lives in `extensions/`. Imports nothing from `@nestjs/*` and uses no request or response object. Runs unchanged behind a CLI, a queue or a test. | By role: `payment.connector.ts`, `fulfillment.router.ts`, `invoice.port.ts`, `refund.policy.ts`, `ledger.gateway.ts`. | Could this run without Nest/HTTP? If yes, it goes in `domain/`. Code that needs Nest or HTTP goes in `extensions/`. |
| `extensions/` | Nest adapters that wire the core to the API and survive regeneration: controllers, modules, guards, interceptors, filters, serializers and mappers, plus the `@Injectable()` providers they call. The concrete adapter for a `domain/` port goes here, such as the Stripe class that implements `PaymentConnector`. | Nest suffixes: `Project.controller.ts`, `Project.service.ts`, `Project.module.ts`, `tenant.guard.ts`. A port adapter keeps its port's role: `stripe-payment.connector.ts`. | Does it translate between Nest or HTTP and the layers below it? |

### Three meanings of "service"

In one codebase the word "service" can mean three things:

1. A generated data service: `src/autogen/Project/Project.service.ts`, the CRUD provider that `apso generate` writes from `.apsorc`.
2. A domain service: hand-written business rules, such as "charge the card, then mark the invoice paid".
3. Any NestJS provider: a class marked `@Injectable()` and registered in a module.

`*.service.ts` is reserved for a NestJS `@Injectable()` provider, which covers meanings 1 and 3. Name domain code by its role, with one of these suffixes:

| Suffix | Use it for |
|--------|-----------|
| `Connector` | A port to an outside system, such as Stripe or an email sender |
| `Gateway` | A port to your own data store or to the Apso API |
| `Router` | Code that picks which connector or policy handles a request |
| `Policy` | A pure rule, such as a refund window or a plan limit |
| `Port` | Any other interface that the domain depends on |

A file or class in `domain/` never uses the suffix `Service`, except the cross-entity domain service below. Write `PaymentConnector`, not `PaymentService`. "Apso service" still means the deployed API as a whole.

Exception: a cross-entity domain service is allowed in `domain/` and may use the suffix `Service` when it coordinates several entities in one business operation. For example, `CheckoutService` in `src/domain/checkout.service.ts` reserves stock, prices the cart and creates the order. The path `domain/` tells it apart from a generated data service, and it still imports nothing from `@nestjs/*`. Prefer a role name when one is clearer, such as `PricingPolicy` for the price rules alone.

## Tenant Scoping in Extensions

On `@apso/cli` 2.0.0 or later, follow the `multi-tenancy` skill's **Scoping Custom Routes and Extension Queries** section for every extension route or service that touches a tenant-owned entity. Use `@Scoped` and `@ScopeWhere` on custom controllers, inject `<Entity>ScopedRepository` from `autogen/guards` (importing `GuardsModule` when `"guards": false`), and restrict `.unscoped()` strictly to authorized cross-tenant jobs or audits disclosed in the pull request description. `ScopedRepository` does not expose `create()`, `query()`, or `createQueryBuilder()`.

Scoped controller example (`@apso/cli` 2.0.0+, using `@Scoped` with `@ScopeWhere()` — prefer `ProjectScopedRepository` below whenever you do not need a raw repository):

```typescript
// src/extensions/Project/ProjectSummary.controller.ts
import { Controller, Get, NotFoundException, Param, ParseIntPipe } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { FindOptionsWhere, Repository } from 'typeorm';
import { Project } from '../../autogen/Project/Project.entity';
import { Permission, Scoped, ScopeWhere } from '../../autogen/guards';

@Controller('reports/projects')
export class ProjectSummaryController {
  constructor(
    @InjectRepository(Project)
    private readonly rawProjects: Repository<Project>,
  ) {}

  @Get(':projectId/summary')
  @Scoped('Project', { key: { projectId: 'id' } })
  @Permission('project:read', 'owner')
  async getSummary(
    @Param('projectId', ParseIntPipe) projectId: number,
    @ScopeWhere() where: FindOptionsWhere<Project>,
  ) {
    const project = await this.rawProjects.findOne({ where: { ...where, id: projectId } });
    if (!project) throw new NotFoundException();
    return { id: project.id, name: project.name, status: project.status };
  }
}
```

Scoped repository service example (`@apso/cli` 2.0.0+, using only real `ScopedRepository` methods — no `create()`, `query()`, or `createQueryBuilder()`):

```typescript
// src/extensions/Project/Project.service.ts
import { Injectable, NotFoundException } from '@nestjs/common';
import { ProjectScopedRepository } from '../../autogen/guards';

@Injectable()
export class ProjectExtensionService {
  constructor(private readonly projects: ProjectScopedRepository) {}

  async listActive() {
    return this.projects.find({ where: { status: 'active' } });
  }

  async countActive() {
    return this.projects.count({ where: { status: 'active' } });
  }

  async createProject(name: string) {
    return this.projects.save({ name, status: 'active' });
  }

  async archive(id: number) {
    const project = await this.projects.findOne({ where: { id } });
    if (!project) throw new NotFoundException();
    await this.projects.update({ id }, { status: 'archived' });
    return this.projects.findOne({ where: { id } });
  }

  async remove(id: number) {
    return this.projects.delete({ id });
  }
}
```

Test every scoped extension with rows seeded in both workspace A and workspace B, asserting both that workspace A succeeds with its exact expected rows or counts and that workspace B is excluded or denied (plus a 403 for callers with no tenant).

## Pattern 1: Custom Action Endpoint

Add a non-CRUD action to an entity (archive, publish, assign, clone).

On `@apso/cli` 2.0.0 or later, use `@Scoped('Project')` (with `@ScopeWhere()` if querying directly) to apply the tenant check to the custom route. Apply the operation permission separately. Use `ProjectScopedRepository` for the queries and writes, passing plain objects to `save(...)` instead of `create()`. Import `GuardsModule` in the extension module when `"guards": false`.

This example assumes that `Project` has a numeric ID, a text `status` field, a tenant scope, and operation permissions.

```typescript
// src/extensions/Project/Project.controller.ts
import { Body, Controller, Param, ParseIntPipe, Post } from '@nestjs/common';
import { ApiTags, ApiOperation } from '@nestjs/swagger';
import { Permission, Scoped } from '../../autogen/guards';
import { ProjectExtensionService } from './Project.service';

@ApiTags('projects')
@Controller('projects')
@Scoped('Project')
export class ProjectExtensionController {
  constructor(private readonly projectService: ProjectExtensionService) {}

  @Post(':id/archive')
  @Permission('project:update', 'owner')
  @ApiOperation({ summary: 'Archive a project' })
  async archive(@Param('id', ParseIntPipe) id: number) {
    return this.projectService.archive(id);
  }

  @Post(':id/clone')
  @Permission('project:create', 'owner')
  @ApiOperation({ summary: 'Copy a project (not its tasks)' })
  async clone(
    @Param('id', ParseIntPipe) id: number,
    @Body() body: { name: string },
  ) {
    return this.projectService.clone(id, body.name);
  }
}
```

```typescript
// src/extensions/Project/Project.service.ts
import { Injectable, NotFoundException } from '@nestjs/common';
import { ProjectScopedRepository } from '../../autogen/guards';

@Injectable()
export class ProjectExtensionService {
  constructor(private readonly projects: ProjectScopedRepository) {}

  async archive(id: number) {
    const project = await this.projects.findOne({ where: { id } });
    if (!project) throw new NotFoundException();
    project.status = 'archived';
    return this.projects.save(project);
  }

  async clone(id: number, newName: string) {
    const project = await this.projects.findOne({ where: { id } });
    if (!project) throw new NotFoundException();
    return this.projects.save({ name: newName, status: project.status });
  }
}
```

## Pattern 2: Aggregation Endpoint

**Raw SQL exception:** `ScopedRepository` does not expose `query()` or `createQueryBuilder()`. Use one `FILTER` query to count rows in several categories, and keep explicit `$1` (or `:org` in a query builder) filtering from verified auth context via `@ScopeWhere()`. Use a raw repository only for the SQL query.

```typescript
import { ForbiddenException, Get } from '@nestjs/common';
import { Permission, Scoped, ScopeWhere } from '../../autogen/guards';

function requireOrganizationId(where: { organizationId?: unknown }): string | number {
  const id = where.organizationId;
  if (typeof id !== 'number' && (typeof id !== 'string' || !id)) {
    throw new ForbiddenException('An organization scope is required');
  }
  return id;
}

@Get('stats')
@Scoped('Project')
@Permission('project:read', 'owner')
@ApiOperation({ summary: 'Get project statistics' })
async getStats(@ScopeWhere() where: { organizationId?: unknown }) {
  const [row] = await this.rawProjects.query(
    `SELECT count(*) AS total,
            count(*) FILTER (WHERE status = 'active') AS active,
            count(*) FILTER (WHERE status = 'archived') AS archived
     FROM project
     WHERE "organizationId" = $1`,
    [requireOrganizationId(where)],
  );
  // count() is a bigint, which the driver returns as a string.
  return { total: Number(row.total), active: Number(row.active), archived: Number(row.archived) };
}
```

## Pattern 3: Bulk Operations

Process multiple records in one request with `ProjectScopedRepository.update(...)`. If a bulk operation must drop to a **raw SQL / query-builder** query (because `ScopedRepository` does not expose `query()` or `createQueryBuilder()`), keep explicit `$1` or `:org` filtering from verified auth context via `@ScopeWhere()`.

```typescript
@Post('bulk/archive')
@Scoped('Project')
@Permission('project:update', 'owner')
@ApiOperation({ summary: 'Archive multiple projects' })
async bulkArchive(@Body() body: { ids: number[] }) {
  const result = await this.projects.update({ id: In(body.ids) }, { status: 'archived' });
  return { archived: result.affected ?? 0 };
}
```

Import `In` from TypeORM and use the scoped repository from Pattern 1.

## Pattern 4: Webhook Receiver

Accept incoming webhooks from external services (Stripe, GitHub, etc.).

```typescript
// src/extensions/Webhook/Webhook.controller.ts
@Controller('webhooks')
export class WebhookController {
  @Post('stripe')
  @ApiOperation({ summary: 'Handle Stripe webhook' })
  async handleStripe(
    @Body() body: any,
    @Headers('stripe-signature') signature: string,
  ) {
    // Verify signature
    // Process event
    return { received: true };
  }
}
```

## Pattern 5: Nested Resource Endpoints

Access child resources through the parent URL.

```typescript
// GET /projects/:projectId/tasks
@Get(':projectId/tasks')
@Scoped('Project', { key: { projectId: 'id' } })
@Permission('task:read', 'owner')
async getProjectTasks(@Param('projectId', ParseIntPipe) projectId: number) {
  return this.tasks.find({
    where: { projectId },
    order: { created_at: 'DESC', id: 'DESC' },
    take: 50,
  });
}

// POST /projects/:projectId/tasks
@Post(':projectId/tasks')
@Scoped('Project', { key: { projectId: 'id' } })
@Permission('task:create', 'owner')
async createProjectTask(
  @Param('projectId', ParseIntPipe) projectId: number,
  @Body() body: CreateTaskDto,
) {
  return this.tasks.save({ ...body, projectId });
}
```

Inject `TaskScopedRepository` as `tasks`. On `@apso/cli` 2.0.0 or later, `@Scoped('Project', { key: { projectId: 'id' } })` checks the parent scope (and `@ScopeWhere()` carries the verified filter if you run a direct query); `TaskScopedRepository` applies the task scope on `find` and `save` (pass plain objects to `save(...)` instead of `create()`).

## Pattern 6: Report Query (hand-written SQL)

**Raw SQL exception:** `ScopedRepository` does not expose `query()` or `createQueryBuilder()`. When a report joins or aggregates across tables, write one SQL query and run it with a raw repository's `query`, keeping explicit `$1` (or `:org` in a query builder) filtering from verified auth context via `@ScopeWhere()`. Read `${CLAUDE_PLUGIN_ROOT}/references/postgres-performance.md` first: its table of wrong-result mistakes (filters on a LEFT JOIN, `NOT IN` with NULLs, joining two child tables before summing, `BETWEEN` on timestamps) applies to every query you write here.

```typescript
// Every project with its open task count and logged hours, including
// projects with neither.
@Get('report')
@Scoped('Project')
@Permission('project:read', 'owner')
async report(@ScopeWhere() where: { organizationId?: unknown }) {
  return this.rawProjects.query(
    `SELECT p.id, p.name,
            (SELECT count(*) FROM task t
              WHERE t."projectId" = p.id
                AND t."organizationId" = p."organizationId"
                AND t.status <> 'done') AS "openTasks",
            coalesce((SELECT sum(e.hours) FROM time_entry e
              WHERE e."projectId" = p.id
                AND e."organizationId" = p."organizationId"), 0) AS hours
     FROM project p
     WHERE p."organizationId" = $1
     ORDER BY p.name, p.id`,
    [requireOrganizationId(where)],
  );
}
```

- Pass every value as a `$n` parameter; never build SQL with string interpolation.
- Use the verified tenant value from Pattern 2. Scope each tenant-owned table in the SQL query.
- Quote camelCase columns (`"projectId"`) and the `"user"` table. Tables are snake_case (`time_entry`).
- Aggregate each child table in its own subquery. Joining `task` and `time_entry` to `project` in one `FROM` and summing multiplies the rows.
- End every `ORDER BY` with a unique column so pages and ties are stable.

## Pattern 7: Agent-callable action (MCP tool)

When the user wants their end users' agents to call a custom route, write it as in Pattern 1 and add `@McpTool` from `@apso/mcp`. TypeScript only, and it needs `@apso/cli` 0.49.0 or later. End users reach the tool at `/mcp`, which needs an `auth` block; the team reaches it at `/mcp/internal` with the API key. Read `${CLAUDE_PLUGIN_ROOT}/references/mcp-and-permissions.md` first.

```typescript
// src/extensions/Invoice/Invoice.controller.ts
import { McpTool } from '@apso/mcp';

export class ApproveInvoiceDto {
  @ApiProperty({ description: 'Why the invoice was approved' })
  @IsString()
  note: string;
}

@Post(':id/approve')
@Scoped('Invoice')
@Permission('invoice:approve', 'owner')
@ApiOperation({ summary: 'Approve an invoice' })
@McpTool({
  name: 'approve_invoice',
  description: 'Approve one invoice by id and record a note. Fails if the invoice is already approved.',
})
approve(@Param('id', ParseIntPipe) id: number, @Body() dto: ApproveInvoiceDto) {
  return this.invoiceService.approve(id, dto.note);
}
```

- Give the tool a snake_case `name` and a `description` that tells an agent what the call does and when it fails.
- Type the body with a DTO class whose fields have `@ApiProperty`. The app fails at start-up on `@Body() body: any` or an inline type such as `{ note: string }`.
- A tool call runs through the same guards as a REST call. On `@apso/cli` 2.0.0 or later, pair `@Scoped('Invoice')` (and `@ScopeWhere()` for direct queries) with `InvoiceScopedRepository` in the service, as in Pattern 1.
- To expose an entity's generated CRUD routes, set `"mcp": true` or `"mcp": ["read"]` on the entity in `.apsorc`. Do not hand-write those.

## Replacing a generated endpoint (not just adding)

The patterns above are *additive* — new routes alongside the generated CRUD. To
**replace** an entity's generated endpoint with your own shape (custom envelope,
Stripe-style prefixed ids, idempotency), the approach depends on the framework,
because some can override a route in place and some can't:

- **NestJS (TypeScript):** set `"http": false` on the entity in `.apsorc` and
  regenerate. The generator still emits the entity, service, DTOs, and module
  (repository + service stay wired) but **omits the controller**, so your
  hand-written controller owns the route with no collision. NestJS controllers
  aren't DI-swappable and Express resolves a same-path collision by registration
  order, so suppression is the supported path.
- **FastAPI (Python):** no flag needed — FastAPI matches routes in **registration
  order**. Register your `APIRouter` for the path **before** the generated
  `autogen_router` is included in `main.py`, and yours wins. (`http: false` is a
  no-op here.)
- **Gin (Go):** Gin **panics** on a duplicate method+path, so you can't override
  by re-registering. Suppress the generated route with `"http": false`
  (tracked in apsoai/cli#95) and register your own.

Rule of thumb: **add** with the patterns above; **replace** by suppressing the
generated controller (NestJS / Gin) or by registration order (FastAPI).

## Extension Structure

Keep extension files mirroring the entity structure. Domain code sits beside `autogen/` and `extensions/`:

```
src/autogen/                      ← Generated from .apsorc (NEVER edit)
  Project/
    Project.service.ts            ← Generated CRUD provider
src/domain/                       ← Framework-free: no @nestjs imports
  payments/
    payment.connector.ts          ← Port: interface PaymentConnector
    refund.policy.ts              ← Pure rule
src/extensions/
  Project/
    Project.controller.ts         ← Custom endpoints
    Project.service.ts            ← Nest provider the controller calls
  Payment/
    stripe-payment.connector.ts   ← Adapter: implements PaymentConnector
  User/
    User.controller.ts
    User.service.ts
  Webhook/
    Webhook.controller.ts         ← External integrations
  common/
    decorators/                   ← Custom decorators
    interceptors/                 ← Response transformation
    pipes/                        ← Input validation
```

The port in `domain/` is a plain interface:

```typescript
// src/domain/payments/payment.connector.ts
export interface PaymentConnector {
  charge(customerId: string, amountCents: number, idempotencyKey: string): Promise<{ chargeId: string }>;
}
```

Its Nest adapter in `extensions/` implements it:

```typescript
// src/extensions/Payment/stripe-payment.connector.ts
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
