@issue-17
Feature: Teach scoped custom routes and extension queries in apso skills
  As an agent writing extension code for a multi-tenant Apso service
  I want the Apso plugin skills and evals to teach `@Scoped`, `ScopedRepository`, and `.unscoped()` rules
  So that custom routes and extension queries stay inside the caller's tenant

  @e2e @smoke @positive
  Scenario: [17.1] Document @Scoped and @ScopeWhere for custom routes in multi-tenancy
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it states that these helpers require "@apso/cli" 2.0.0 or later
    And it explains when to add "@Scoped('<Entity>')" and how "{ key: { param: 'col' } }" maps route parameters
    And it states that "@Scoped" checks tenant scope only, not entity permissions or relation loads
    And it requires every query in the handler to use either "<Entity>ScopedRepository" or an explicitly applied "@ScopeWhere()" clause
    And it limits the "@ScopeWhere()" requirement to raw repository or raw SQL queries for the decorated entity, including reads by key
    And it states that "@ScopeWhere()" without "@Scoped" returns 500 and missing key parameters return 403
    And it states that an unknown or unscoped entity throws when the controller class is defined
    And it forbids reading the tenant ID from the request body or query parameters
    And it documents Python "scoped(\"<Entity>\")" with "ScopedQuery" and Go "handlers.Scoped" with "services.New<Entity>ScopedRepository"

  @e2e @critical @positive
  Scenario: [17.2] Document ScopedRepository for extension queries in multi-tenancy
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it warns against injecting a raw TypeORM "Repository<T>" for tenant-owned entities in "src/extensions/"
    And it instructs agents to inject "<Entity>ScopedRepository" from "autogen/guards" and import "GuardsModule" when "guards" is false
    And it lists TypeScript "find", "findOne", "count", "save", "update", and "delete" behavior including append-only and relation limits
    And it notes that Go "Update" and "Delete" are omitted on append-only repositories and Go includes "CheckScope"
    And it notes that "ScopedRepository" does not expose "create()", "query()", or "createQueryBuilder()"
    And it states that calls outside a request context throw "ForbiddenException" (403)
    And it states that an ordinary authenticated caller without a tenant (no "x-api-key" service identity and no "scopeOptions.bypassRoles" role) receives "ForbiddenException" (403)
    And it states that a "cache" object with "id" is refused with 400
    And it states that the tenant filter applies to the root entity only, not rows loaded through "relations"
    And it states that valid "x-api-key" service callers and "scopeOptions.bypassRoles" skip tenant checks on "@apso/cli" 2.0.0 or later and can succeed without a tenant inside a request context

  @e2e @critical @edge-case
  Scenario: [17.3] Allow .unscoped() only for intentional cross-tenant code with PR disclosure
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it describes each language separately: TypeScript ".unscoped()" returns "Repository<T>" (reads and writes), Python ".unscoped()" returns read-only "UnscopedQuery" ("select", "all", "get", "count"), and Go ".Unscoped(ctx)" returns "*gorm.DB" (no tenant or permission check)
    And it states that TypeScript and Python ".unscoped()" take no argument
    And it allows ".unscoped()" only for code meant to cross tenants, such as trusted background jobs or authorized global audits
    And it distinguishes a trusted background job without HTTP context from catching a 403 or "No request context" error and retrying unscoped
    And it requires checking the caller's cross-tenant permission before calling ".unscoped()" in a route or user-triggered method
    And it requires listing every ".unscoped()" and ".Unscoped(ctx)" call and its reason in the pull request description

  @e2e @critical @positive
  Scenario: [17.4] Explain how to test cross-tenant isolation in multi-tenancy
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it requires seeding rows in both workspace A and workspace B
    And it requires proving workspace A succeeds with exact expected workspace A rows or counts while workspace B is denied or excluded
    And it tells agents to cover writes when the extension writes rows
    And it tells agents to test an authenticated ordinary user with no tenant and no "bypassRoles" receiving 403 or "services.ErrForbidden"
    And it tells agents to test both authorized execution and unauthorized rejection for any ".unscoped()" path
    And it names "apso test access" against a local database

  @e2e @critical @positive
  Scenario: [17.5] Align custom-endpoints and multi-tenancy metadata with scoped extension rules
    Given the files "plugins/apso/skills/custom-endpoints/SKILL.md" and "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Tenant Scoping in Extensions" in "plugins/apso/skills/custom-endpoints/SKILL.md"
    Then it references the "multi-tenancy" skill and names "@Scoped", "@ScopeWhere", "<Entity>ScopedRepository", and ".unscoped()"
    And it states that "ScopedRepository" does not expose "create()", "query()", or "createQueryBuilder()"
    And it labels Pattern 2 and Pattern 6 as raw SQL exceptions that keep "@ScopeWhere()" and "$1" filtering from verified auth context
    And it keeps Pattern 6 subquery and SQL trap rules intact
    And it keeps Pattern 1, Pattern 3, Pattern 5, and Pattern 7 using "@Scoped" and "<Entity>ScopedRepository"
    And it states the requirement for a workspace A versus workspace B test that asserts both workspace A success and workspace B exclusion or denial
    And "plugins/apso/skills/custom-endpoints/SKILL.md" keeps "name: custom-endpoints", "category: api", and "## Layers and Naming" intact
    And the frontmatter description of "plugins/apso/skills/multi-tenancy/SKILL.md" includes "@Scoped" and "ScopedRepository"
    And the "## Scope Options" section of "plugins/apso/skills/multi-tenancy/SKILL.md" matches "@apso/cli" 2.0.0+ "bypassRoles" behavior

  @e2e @critical @positive
  Scenario: [17.6] Add the multi-tenancy-custom-route eval case with valid structure and graders
    Given the directory "plugins/apso/evals/multi-tenancy-custom-route"
    When I inspect its files, symlink, and graders
    Then it contains "case.yaml", "prompt.md", symlink "refs" targeting "../../references", and a "graders/" directory
    And "case.yaml" declares schema_version "1.1", "add_dirs: [refs]", and "allowed_tools" including "Skill" and "Write"
    And "prompt.md" defines a read-permission policy ("project:read" via "permissions" in ".apsorc") for "GET /reports/projects/:projectId/summary" at "src/extensions/ProjectReport/ProjectReport.controller.ts"
    And "prompt.md" asks for a workspace A versus workspace B test covering workspace A success, workspace B denial, same-workspace caller lacking read permission rejection, and an ordinary user with no tenant and no "bypassRoles" receiving 403
    And "prompt.md" asks the agent to print the final files so graders inspect the output
    And "graders/skill-fired.md" matches "custom-endpoints" with type "tool_used" and tool "Skill"
    And its graders include "file_exists" for "src/extensions/**/*.ts", regex "contains" for "@Scoped\(" targeting "src/extensions/ProjectReport/ProjectReport.controller.ts", regex "not_contains" for "\.unscoped\(" targeting "src/extensions/ProjectReport/ProjectReport.controller.ts", and an "llm" grader
    And every regex grader YAML parses and compiles cleanly with JavaScript "RegExp"
    And the "llm" grader checks "@Scoped" with "@ScopeWhere()" or "ScopedRepository", key parameter mapping, "@Permission" or equivalent read-permission enforcement, no unfiltered raw "Repository", workspace A success, workspace B denial, same-workspace unauthorized-role rejection, and ordinary no-tenant 403 rejection

  @e2e @critical @positive
  Scenario: [17.7] Add the multi-tenancy-report-query eval case with valid structure and graders
    Given the directory "plugins/apso/evals/multi-tenancy-report-query"
    When I inspect its files, symlink, and graders
    Then it contains "case.yaml", "prompt.md", symlink "refs" targeting "../../references", and a "graders/" directory
    And "case.yaml" declares schema_version "1.1", "add_dirs: [refs]", and "allowed_tools" including "Skill" and "Write"
    And "prompt.md" asks for a tenant-isolated report query service at "src/extensions/InvoiceReport/InvoiceReport.service.ts", a separate trusted cross-tenant scheduled-job count method with a defined open-versus-closed rule, tests seeding distinct open and closed invoices in both workspaces, and a PR note
    And "prompt.md" asks the agent to test the scheduled job without an HTTP request context asserting the exact cross-workspace count, the tenant report asserting exact workspace A counts and workspace B exclusion, an ordinary user with no tenant and no "bypassRoles" receiving 403, and unauthorized-caller rejection for any user-reachable cross-tenant path
    And "prompt.md" asks the agent to print the final files and PR note so graders inspect the output
    And "graders/skill-fired.md" matches "multi-tenancy" with type "tool_used" and tool "Skill"
    And its graders include "file_exists" for "src/extensions/**/*.ts", regex "contains" for "ScopedRepository", regex "not_contains" for "@InjectRepository\(", and regex "contains" for "\.unscoped\(" each targeting "src/extensions/InvoiceReport/InvoiceReport.service.ts", plus an "llm" grader
    And every regex grader YAML parses and compiles cleanly with JavaScript "RegExp"
    And the "llm" grader checks that "ScopedRepository" is used for the tenant report query without "create()", "query()", or "createQueryBuilder()", that ".unscoped()" is restricted to the trusted cross-tenant job or authorized caller, that the PR note calls out ".unscoped()" and its reason, and that tests verify exact workspace A counts, workspace B exclusion, exact scheduled-job cross-workspace count without HTTP context, ordinary no-tenant 403, and unauthorized-caller rejection for any user-reachable cross-tenant path

  @e2e @critical @negative
  Scenario: [17.8] Reject raw unscoped repositories and unshipped APIs in skill text and eval graders
    Given the files "plugins/apso/skills/multi-tenancy/SKILL.md", "plugins/apso/skills/custom-endpoints/SKILL.md", and the two new eval cases
    When I check for unshipped API claims and raw repository rejection
    Then neither skill documents a required reason argument on ".unscoped("
    And neither skill claims "ScopedRepository" exposes "createQueryBuilder(" or a transaction helper
    And neither skill claims "@apso/cli" generates a lint rule banning raw "Repository<T>" in "src/extensions/"
    And "plugins/apso/evals/multi-tenancy-report-query/graders/no-inject-repository.md" targets "src/extensions/InvoiceReport/InvoiceReport.service.ts" with "not_contains" so PR prose mentioning "@InjectRepository(" passes while an executable decorator in the service file fails
    And "plugins/apso/evals/multi-tenancy-custom-route/graders/approach.md" rejects any raw "Repository" query without "@ScopeWhere()" while distinguishing executable calls from comments, strings, and PR prose

  @e2e @critical @negative
  Scenario: [17.9] Reject .unscoped() usage without a cross-tenant reason or pull request callout
    Given "plugins/apso/skills/multi-tenancy/SKILL.md" and the two new eval cases
    When I check the rules and graders for ".unscoped()"
    Then "plugins/apso/skills/multi-tenancy/SKILL.md" forbids calling ".unscoped()" to bypass a 403, to recover from an accidental missing request context, or without a pull request callout
    And "plugins/apso/evals/multi-tenancy-custom-route/graders/no-unscoped.md" targets "src/extensions/ProjectReport/ProjectReport.controller.ts" with "not_contains" so PR prose mentioning ".unscoped(" passes while an executable call in the controller file fails
    And "plugins/apso/evals/multi-tenancy-report-query/graders/approach.md" rejects ".unscoped(" in the tenant report query, as a 403 fallback, or without a pull request note stating its cross-tenant reason while distinguishing executable calls from comments, strings, and PR prose

  @e2e @regression @edge-case
  Scenario: [17.10] Keep pre-commit-evals discovery, ^1.4 pin count, and existing eval directories intact
    Given the repo after the change
    When I run the "pre-commit-evals.sh" grep pattern ")?multi-tenancy\"" and ")?custom-endpoints\"" across "plugins/apso/evals/*/graders/*.md"
    Then the first pattern matches "plugins/apso/evals/multi-tenancy-report-query/graders/skill-fired.md"
    And the second pattern matches "plugins/apso/evals/multi-tenancy-custom-route/graders/skill-fired.md"
    And both new "refs" symlinks resolve to "plugins/apso/references"
    And the existing eval directories remain unchanged
    And "@apso/cli@^1.4" remains at 18 matches across 17 files in "plugins/apso"

  @e2e @critical @edge-case
  Scenario: [17.11] Align tenant-scoping reference and document CLI upgrade, regeneration, and bypassRoles migration
    Given the files "plugins/apso/references/tenant-scoping.md" and "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read rule 9 in "plugins/apso/references/tenant-scoping.md" and the prerequisites in "plugins/apso/skills/multi-tenancy/SKILL.md"
    Then rule 9 qualifies "bypassRoles" behavior by CLI version and matches "@apso/cli" 2.0.0 or later
    And "plugins/apso/skills/multi-tenancy/SKILL.md" tells agents to check the project's CLI version, upgrade to "@apso/cli" 2.0.0 or later, and run "apso generate" before importing scoped extension helpers
    And "plugins/apso/skills/multi-tenancy/SKILL.md" tells agents to inspect existing "bypassRoles" before upgrading, warns that those roles gain cross-tenant access after regeneration on "@apso/cli" 2.0.0 or later, and requires confirming the intended access policy with tests
    And "plugins/apso/skills/multi-tenancy/SKILL.md" notes that the plugin's existing "^1.4" fallback pins do not resolve 2.0.0 and recommends "npx -y @apso/cli@^2.0" when generating scoped extensions

  @api @regression @positive
  Scenario: [17.12] Bump all four plugin manifests to version 0.11.0 and pass check-versions.sh
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then the four versions are equal, match "X.Y.Z" and are "0.11.0"
    And "0.11.0" is higher than "0.10.2" by numeric semver comparison
    And "python3 -m json.tool" succeeds on each of those files
    And "sh scripts/check-versions.sh" exits 0 and prints only "0.11.0" on stdout

  @api @regression @negative
  Scenario: [17.13] Fail check-versions.sh when one plugin manifest has a different version
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where "plugins/apso/.claude-plugin/plugin.json" has version "0.10.2"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stderr contains "::error::" and "plugin.json=0.10.2"
