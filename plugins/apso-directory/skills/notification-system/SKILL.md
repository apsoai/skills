---
name: notification-system
category: integrations
description: "Add notification entities to a schema. In-app notifications, email digests, delivery preferences, and read/unread tracking. Triggers on \"add notifications\", \"notification schema\", \"in-app notifications\", \"alert system\", \"notification preferences\"."
---

# Notification System Patterns

Add in-app notifications, delivery preferences, and notification history.

**Tenant scoping:** whenever you write `scopeBy`, follow `${CLAUDE_PLUGIN_ROOT}/references/tenant-scoping.md`, and run its checklist before you print the final `.apsorc`. The examples below assume each scoped entity also has a many-to-one relationship to `Organization`, which creates `organizationId`. Include it in the schema you write.

## Pattern 1: Basic Notifications

A notification entity with read/unread tracking and linking to the source action.

```json
{
  "entities": [
    {
      "name": "Notification",
      "created_at": true,
      "scopeBy": "organizationId",
      "fields": [
        { "name": "type", "type": "text", "length": 50 },
        { "name": "title", "type": "text", "length": 200 },
        { "name": "body", "type": "text", "nullable": true },
        { "name": "entityType", "type": "text", "length": 50, "nullable": true },
        { "name": "entityId", "type": "text", "length": 50, "nullable": true },
        { "name": "actionUrl", "type": "text", "nullable": true },
        { "name": "isRead", "type": "boolean", "default": "false" },
        { "name": "readAt", "type": "timestamptz", "nullable": true }
      ],
      "indexes": [
        { "fields": ["recipientId", "isRead", "created_at"] },
        { "fields": ["organizationId", "created_at"] }
      ]
    }
  ],
  "relationships": [
    {"from": "Notification", "to": "User", "type": "ManyToOne", "to_name": "recipient", "index": true},
    {"from": "Notification", "to": "User", "type": "ManyToOne", "to_name": "actor", "nullable": true, "index": true},
    {"from": "Notification", "to": "Organization", "type": "ManyToOne", "index": true}
  ]
}
```

The `type` field drives rendering: `"task_assigned"`, `"comment_added"`, `"invoice_paid"`, etc.

The `entityType` + `entityId` fields link to the source record so the notification can deep-link to the relevant page.

## Pattern 2: With Delivery Preferences

Let users control which notifications they receive and through which channels.

```json
{
  "entities": [
    {
      "name": "NotificationPreference",
      "scopeBy": "userId",
      "created_at": true,
      "updated_at": true,
      "fields": [
        { "name": "notificationType", "type": "text", "length": 50 },
        { "name": "inApp", "type": "boolean", "default": "true" },
        { "name": "email", "type": "boolean", "default": "true" },
        { "name": "push", "type": "boolean", "default": "false" }
      ],
      "indexes": [
        { "fields": ["userId", "notificationType"], "unique": true }
      ]
    }
  ],
  "relationships": [
    {"from": "NotificationPreference", "to": "User", "type": "ManyToOne", "index": true}
  ]
}
```

## Pattern 3: With Email Digest Tracking

Track which notifications have been sent via email and batch them into digests.

```json
{
  "entities": [
    {
      "name": "NotificationDelivery",
      "scopeBy": "organizationId",
      "created_at": true,
      "fields": [
        { "name": "channel", "type": "enum", "values": ["in_app", "email", "push", "slack"] },
        { "name": "status", "type": "enum", "values": ["pending", "sent", "failed", "bounced"], "default": "pending" },
        { "name": "sentAt", "type": "timestamptz", "nullable": true },
        { "name": "failureReason", "type": "text", "nullable": true }
      ],
      "indexes": [
        { "fields": ["channel", "status"] }
      ]
    }
  ],
  "relationships": [
    {"from": "NotificationDelivery", "to": "Notification", "type": "ManyToOne", "index": true},
    {"from": "NotificationDelivery", "to": "Organization", "type": "ManyToOne", "index": true}
  ]
}
```

## Choosing the Right Pattern

| Need | Pattern |
|------|---------|
| Simple in-app bell icon with unread count | Basic (Pattern 1) |
| Users control what they get notified about | + Preferences (Pattern 2) |
| Email digests, multi-channel delivery | + Delivery Tracking (Pattern 3) |

Start with Pattern 1. Add preferences and delivery tracking when user feedback demands it.


## When you're done

After editing `.apsorc`, run `apso schema validate --local` (or the `validate_schema` MCP tool), fix every error, and run it again until it passes. If `apso` is missing or older than 0.50, install or update it using the guide at https://docs.apso.ai/get-started/quickstart. If no check could run, say so in your report instead of calling the schema valid.
