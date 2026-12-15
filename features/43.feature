@issue-43
Feature: Document apso test access in the auth-setup skill
  As an agent setting up auth and access rules with the Apso plugin
  I want the auth-setup skill to tell me to run `apso test access`
  So that I prove the access rules on the project's own schema before I report the work done

  @e2e @smoke @positive
  Scenario: [43.1] The Verify step runs apso test access with one example run
    Given the file "plugins/apso/skills/auth-setup/SKILL.md"
    When I read the section "### Step 6: Verify"
    Then it contains a bash block with the command "apso test access" after the curl checks
    And it contains one example output block with a line starting "ok  ", a rule line starting "R0", and the line "Access rules passed."

  @e2e @critical @negative
  Scenario: [43.2] A failed access run is not reported as done
    Given the file "plugins/apso/skills/auth-setup/SKILL.md"
    When I read the text next to the "apso test access" example
    Then it says the command exits 1 when any rule fails
    And it tells the agent to fix each case listed under "Failed cases:" and run "apso test access" again until it exits 0
    And it tells the agent that a step line starting "FAIL" with no "Failed cases:" section is a build, start or database problem to fix first

  @e2e @regression @edge-case
  Scenario: [43.3] The skill states the version gate, flags and database each language uses
    Given the file "plugins/apso/skills/auth-setup/SKILL.md"
    When I read the text next to the "apso test access" example
    Then it says "apso test access" needs "@apso/cli" 0.49.0 or later
    And it names the flags "--json" and "--verbose"
    And it says TypeScript services run on a local PGlite database and Python and Go services use the database in "DATABASE_URL"
    And it says rows for two test tenants are created and deleted, so "DATABASE_URL" must point at a local database, never a shared or production one

  @e2e @regression @positive
  Scenario: [43.4] The roles and permissions section points to apso test access
    Given the file "plugins/apso/skills/auth-setup/SKILL.md"
    When I read the section "## Roles, permissions and agent access"
    Then it says to run "apso test access" after setting "permissions", "scopeBy" or "mcp"

  @e2e @critical @negative
  Scenario: [43.5] The eval graders accept apso test access as a real command
    Given the graders "plugins/apso/evals/auth-setup-betterauth/graders/apso-setup-steps.md" and "plugins/apso/evals/api-builder-local/graders/apso-steps.md"
    When I read each list of real Apso CLI commands
    Then each list includes "apso test access"
    And "sh scripts/pre-commit-evals.sh auth-setup-betterauth" passes

  @e2e @critical @positive
  Scenario: [43.6] The plugin version moves to 0.8.10 in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is "0.8.10"
    And "python3 -m json.tool" succeeds on each of those files
