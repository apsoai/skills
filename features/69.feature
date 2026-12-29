@issue-69
Feature: Guide Apso service clients through the SDK
  As an agent that connects an application to Apso
  I want a dedicated API client skill
  So that generated CRUD calls follow the published SDK and PostgREST contract

  @e2e @smoke @positive
  Scenario: [69.1] Find the client skill from the required trigger phrases
    Given the file "plugins/apso/skills/api-client/SKILL.md"
    When I read its frontmatter
    Then its name is "api-client"
    And its category is "integrations"
    And its category is "integrations"
    And its description contains "call the Apso API"
    And its description contains "connect frontend to Apso"
    And its description contains "query Apso from a worker"
    And its description contains "use @apso/sdk"

  @e2e @critical @positive
  Scenario: [69.2] Run SDK examples for generated CRUD, filters and pagination
    Given the published package "@apso/sdk@2.0.0"
    When I execute the skill's SDK examples against a local HTTP fixture
    Then the examples use the published client constructor and methods
    And the fixture receives list, get, create, update and delete requests for "WebhookEvents"
    And the list request uses "decision=eq.pending", "limit=10" and "offset=20"
    And the list request has no "page" query parameter

  @e2e @critical @negative
  Scenario: [69.3] Limit raw fetch guidance to custom extension routes
    Given the file "plugins/apso/skills/api-client/SKILL.md"
    When I read its transport guidance
    Then it requires "@apso/sdk" for generated CRUD
    And it reserves raw "fetch" for custom routes in "src/extensions/"
    And no raw fetch example calls generated CRUD

  @e2e @regression @negative
  Scenario: [69.4] Correct obsolete HTTP query and route guidance
    Given the new client skill and "plugins/apso/skills/api-builder/SKILL.md"
    When I read the HTTP query guidance
    Then it specifies exact entity route names such as "/WebhookEvents"
    And it specifies "decision=eq.pending", "limit=10" and "offset=20"
    And it rejects "/webhook-events", "decision=pending" and "page" as generated PostgREST request syntax
    And the API builder has no recommended legacy query syntax

  @e2e @critical @negative @security
  Scenario: [69.5] Keep service API keys on the server
    Given the file "plugins/apso/skills/api-client/SKILL.md"
    When I read its authentication guidance
    Then it prohibits manual "APSO_API_KEY" configuration on an Apso Cloud service
    And it instructs clients to use the provisioned service API key
    And it explains "APSO_SERVICE_TOKEN_JWKS_URL" and gateway validation of "x-api-key"
    And it keeps "x-api-key" server-side
    And it directs browser apps through their own backend proxy
    And no browser example contains a service API key

  @e2e @regression @positive
  Scenario: [69.6] Discover the skill from related guidance and pass plugin checks
    Given the repo after the change
    When I read the "api-builder" and "custom-endpoints" skills
    Then each links to the new "api-client" skill
    And each link resolves to an existing file
    And all four Apso manifests are valid JSON
    And their versions match the required minor release bump
    And the affected skill evals pass
