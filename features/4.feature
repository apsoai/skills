@issue-4
Feature: Wire domain events into a Go service with the go/domainevents library
  As a developer with a Go / GORM Apso service
  I want the domain-events skill to show me how to install and register go/domainevents
  So that every opted-in write emits a durable event and I write no outbox engine code

  @e2e @smoke @positive
  Scenario: [4.1] Wire a Go service with go/domainevents and the generated EventEmittingModels manifest
    Given the user asks for domain events on the "Order" entity of a Go service
    When the agent answers with the domain-events skill
    Then the response contains "github.com/apsoai/apso-packages/go/domainevents"
    And the response contains "domainevents.Register"
    And the response contains "EventEmittingModels"

  @e2e @critical @positive
  Scenario: [4.2] Configure delivery for a Go service with EVENTS_DESTINATION and stop the poller with handle.Stop()
    Given the user asks for webhook delivery of "Order" events in a Go service
    When the agent answers with the domain-events skill
    Then the response contains "EVENTS_DESTINATION"
    And the response contains ".Stop()"

  @e2e @critical @negative
  Scenario: [4.3] Do not write a hand-made outbox struct, model hook or relay for a Go service
    Given the user asks for domain events on the "Order" entity of a Go service
    When the agent answers with the domain-events skill
    Then the response does not match "func \([^)]*\) After(Create|Update|Delete|Save)\("
    And the response does not match "type \w*(Outbox|DomainEvent)\w* struct"
    And the response does not match "Callback\(\)\.(Create|Update|Delete)\(\)"
    And the response does not contain "@apso/domain-events"

  @e2e @regression @edge-case
  Scenario: [4.4] State which Go write paths emit no event or a partial event
    Given the user asks which "Order" writes in a Go service do not emit an event
    When the agent answers with the domain-events skill
    Then the response says that raw SQL through "Exec" or "Raw" emits no event
    And the response says that a bulk "Model(...).Where(...).Updates(...)" call emits one event with only the "Model(...)" value
    And the response says not to use "Session{SkipHooks: true}" on an opted-in entity

  @e2e @regression @edge-case
  Scenario: [4.5] State that Go compiles the Kafka and AWS SDK dependencies into each binary
    Given the user asks if a webhook-only Go service binary contains the Kafka client
    When the agent answers with the domain-events skill
    Then the response says that the Kafka and AWS SDK packages are compiled into every binary

  @e2e @regression @positive
  Scenario: [4.6] Keep the TypeScript steps for a TypeScript service
    Given the user asks for domain events on the "Order" entity of a TypeScript service
    When the agent answers with the domain-events skill
    Then the response contains "@apso/domain-events"
    And the response contains "DomainEventsModule.forRoot"

  @e2e @critical @edge-case
  Scenario: [4.7] Write opted-in Go entities and semantic events inside db.Transaction
    Given the user asks for "order.created" and "order.paid" events in a Go service
    When the agent answers with the domain-events skill
    Then the response calls "db.Transaction(" or "db.WithContext(ctx).Transaction("
    And the response writes the "order.paid" event with "tx.Create" inside the same "db.Transaction" as the status change
    And the response says that consumers dedupe on the event "id"
