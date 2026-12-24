---
name: audit-trail
category: data
description: Add audit logging and change tracking to a schema. Tracks who created, updated, or deleted records and maintains a change history. Triggers on "add audit trail", "track changes", "who changed what", "change history", "activity log".
---

# Audit Trail Patterns

Track who did what and when. From simple timestamp fields to full change history with diffs.

**Tenant scoping:** whenever you write `scopeBy`, follow `${CLAUDE_PLUGIN_ROOT}/references/tenant-scoping.md`, and run its checklist before you print the final `.apsorc`. The examples below assume each scoped entity also has a many-to-one relationship to `Organization`, which creates `organizationId`. Include it in the schema you write.

## Pattern 1: Timestamp Fields (Baseline)

Use `created_at` and `updated_at` for records that can change. For write-once records, keep `created_at` and omit `updated_at`.

```json
{
  "name": "Project",
  "created_at": true,
  "updated_at": true,
  "fields": [...]
}
```

This generates `created_at` and `updated_at` columns managed automatically by the ORM.

## Pattern 2: Created/Updated By

Track which user made changes. Add `createdBy` and `updatedBy` relationships to your entities.

```json
{
  "entities": [
    {
      "name": "Project",
      "created_at": true,
      "updated_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "name", "type": "text", "length": 100 },
        { "name": "status", "type": "enum", "values": ["active", "archived"], "default": "active" }
      ]
    }
  ],
  "relationships": [
    {"from": "Project", "to": "User", "type": "ManyToOne", "to_name": "createdBy", "index": true},
    {"from": "Project", "to": "User", "type": "ManyToOne", "to_name": "updatedBy", "nullable": true, "index": true}
  ]
}
```

**When to use:** When you need to show "Created by Jane, last updated by Bob" in the UI. Low overhead, no extra tables.

## Write-once records

Set `appendOnly: true` on `ActivityLog` and `ChangeRecord` instead of setting `permissions.update` and `permissions.delete` to empty lists. Keep `created_at` and omit `updated_at`. To correct an entry, add a new record in the same organization.

Apso generates create and read operations. It omits update and delete routes and service methods. Direct SQL can still change rows. Use separate database controls, such as revoking `UPDATE` and `DELETE` from the application role.

Run `apso schema validate` and `apso schema lint`. Lint accepts an append-only record without `updated_at`. Use `RESTRICT` or `NO ACTION` on the record's foreign keys. See [Create a write-once entity](https://docs.apso.ai/schema/entities#create-a-write-once-entity).

## Pattern 3: Activity Log

A dedicated entity that records every significant action in the system.

```json
{
  "entities": [
    {
      "name": "ActivityLog",
      "appendOnly": true,
      "created_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "action", "type": "enum", "values": ["create", "update", "delete", "archive", "restore", "assign", "invite", "login"] },
        { "name": "entityType", "type": "text", "length": 50 },
        { "name": "entityId", "type": "text", "length": 50 },
        { "name": "description", "type": "text", "nullable": true },
        { "name": "metadata", "type": "json-plain", "nullable": true },
        { "name": "ipAddress", "type": "text", "length": 45, "nullable": true }
      ],
      "indexes": [
        { "fields": ["organizationId", "entityType", "entityId"] },
        { "fields": ["organizationId", "created_at"] },
        { "fields": ["organizationId", "action"] }
      ]
    }
  ],
  "relationships": [
    {"from": "ActivityLog", "to": "User", "type": "ManyToOne", "to_name": "actor", "index": true},
    {"from": "ActivityLog", "to": "Organization", "type": "ManyToOne", "index": true}
  ]
}
```

The `metadata` field stores action-specific context as JSON:
```json
{
  "previousStatus": "active",
  "newStatus": "archived",
  "reason": "Project completed"
}
```

**When to use:** Compliance requirements, admin dashboards, "activity feed" features.

## Pattern 4: Change History with Diffs

Track exact field-level changes for critical entities.

```json
{
  "entities": [
    {
      "name": "ChangeRecord",
      "appendOnly": true,
      "created_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "entityType", "type": "text", "length": 50 },
        { "name": "entityId", "type": "text", "length": 50 },
        { "name": "fieldName", "type": "text", "length": 50 },
        { "name": "oldValue", "type": "text", "nullable": true },
        { "name": "newValue", "type": "text", "nullable": true },
        { "name": "changeType", "type": "enum", "values": ["create", "update", "delete"] }
      ],
      "indexes": [
        { "fields": ["entityType", "entityId", "created_at"] },
        { "fields": ["organizationId", "created_at"] }
      ]
    }
  ],
  "relationships": [
    {"from": "ChangeRecord", "to": "User", "type": "ManyToOne", "to_name": "changedBy", "index": true},
    {"from": "ChangeRecord", "to": "Organization", "type": "ManyToOne", "index": true}
  ]
}
```

**When to use:** Regulated industries, financial apps, anything where "show me exactly what changed" is a requirement.

## Choosing the Right Pattern

| Need | Pattern | Storage Cost |
|------|---------|-------------|
| "When was this created/updated?" | Timestamps (Pattern 1) | Zero extra tables |
| "Who created/updated this?" | CreatedBy/UpdatedBy (Pattern 2) | Zero extra tables, 2 FK columns |
| "What happened in this organization?" | Activity Log (Pattern 3) | 1 extra table, 1 row per action |
| "What exactly changed in this field?" | Change History (Pattern 4) | 1 extra table, 1 row per field change |

For records that can change, start with Pattern 1 and add Pattern 2 to track users. Add Pattern 3 or 4 only when you have a specific use case.


## When you're done

After editing `.apsorc`, run `apso schema validate --local` (or the `validate_schema` MCP tool), fix every error, and run it again until it passes. If `apso` is missing or older than 0.50, run `npx -y @apso/cli@^1.4 schema validate --local`. If no check could run, say so in your report instead of calling the schema valid.
