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
    And it states that handlers must pass "@ScopeWhere()" into every TypeORM query, including reads by key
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
    And it states that calls outside a request context or without a tenant throw "ForbiddenException" (403)
    And it states that a "cache" object with "id" is refused with 400
    And it states that the tenant filter applies to the root entity only, not rows loaded through "relations"
    And it states that valid "x-api-key" service callers and "scopeOptions.bypassRoles" skip tenant checks on "@apso/cli" 2.0.0 or later

  @e2e @critical @security
  Scenario: [17.3] Restrict unscoped access to authorized cross-tenant code and require PR disclosure
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it describes each language's return type and operations separately: TypeScript ".unscoped()" returns "Repository<T>" (reads and writes), Python ".unscoped()" returns read-only "UnscopedQuery" ("select", "all", "get", "count"), and Go ".Unscoped(ctx)" returns "*gorm.DB" (no tenant or permission check)
    And it states that TypeScript and Python ".unscoped()" take no argument
    And it limits ".unscoped()" to code meant to cross tenants, such as deliberately trusted background jobs or authorized global audits
    And it distinguishes a trusted background job without HTTP context from catching a 403 or "No request context" error and retrying unscoped
    And it forbids calling ".unscoped()" to bypass a 403 or an accidental missing request context
    And it requires checking the caller's cross-tenant permission before calling ".unscoped()" in a route or user-triggered method
    And it requires listing every ".unscoped()" and ".Unscoped(ctx)" call and its reason in the pull request description

  @e2e @critical @positive
  Scenario: [17.4] Explain how to test cross-tenant isolation in multi-tenancy
    Given the file "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Scoping Custom Routes and Extension Queries"
    Then it requires seeding rows in both workspace A and workspace B
    And it requires proving workspace A succeeds with exact expected workspace A rows or counts while workspace B is denied or excluded
    And it tells agents to cover writes when the extension writes rows
    And it tells agents to test a caller with no tenant receiving 403 or "services.ErrForbidden"
    And it tells agents to test both authorized execution and unauthorized rejection for any ".unscoped()" path
    And it names "apso test access" against a local database

  @e2e @critical @positive
  Scenario: [17.5] Align custom-endpoints and multi-tenancy metadata with the scoped extension rules
    Given the files "plugins/apso/skills/custom-endpoints/SKILL.md" and "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read the section "## Tenant Scoping in Extensions" in "plugins/apso/skills/custom-endpoints/SKILL.md"
    Then it references the "multi-tenancy" skill and names "@Scoped", "@ScopeWhere", "<Entity>ScopedRepository", and ".unscoped()"
    And it includes a complete "@apso/cli" 2.0.0+ scoped controller and scoped repository example without calling "create()", "query()", or "createQueryBuilder()" on "ScopedRepository"
    And it states the requirement for a workspace A versus workspace B test that asserts both workspace A success and workspace B exclusion or denial
    And "plugins/apso/skills/custom-endpoints/SKILL.md" labels Pattern 2, Pattern 3, and Pattern 6 as raw SQL or query-builder examples that keep explicit "$1" or ":org" filtering from verified auth context
    And "plugins/apso/skills/custom-endpoints/SKILL.md" keeps Pattern 6 subquery and SQL trap rules intact
    And "plugins/apso/skills/custom-endpoints/SKILL.md" notes the "@apso/cli" 2.0.0+ scoped helpers on Pattern 1, Pattern 5, and Pattern 7
    And the frontmatter description of "plugins/apso/skills/multi-tenancy/SKILL.md" includes "@Scoped" and "ScopedRepository"
    And the "## Scope Options" section of "plugins/apso/skills/multi-tenancy/SKILL.md" matches "@apso/cli" 2.0.0+ "bypassRoles" behavior

  @e2e @critical @positive
  Scenario: [17.6] Add the multi-tenancy-custom-route eval case with valid structure and graders
    Given the directory "plugins/apso/evals/multi-tenancy-custom-route"
    When I inspect its files, symlink, and graders
    Then it contains "case.yaml", "prompt.md", symlink "refs" targeting "../../references", and a "graders/" directory
    And "case.yaml" declares schema_version "1.1", "add_dirs: [refs]", and "allowed_tools" including "Skill" and "Write"
    And "prompt.md" asks for a custom TypeScript endpoint under "src/extensions/" with a path outside the entity route and a cross-tenant test seeding both workspaces
    And "prompt.md" asks the agent to print the final files so regex graders inspect the output
    And "graders/skill-fired.md" matches "custom-endpoints" with type "tool_used" and tool "Skill"
    And its graders include "file_exists" for "src/extensions/**/*.ts", regex checks for "@Scoped(" and absence of ".unscoped(", and an "llm" grader
    And the "llm" grader checks "@Scoped" with "@ScopeWhere()" or "ScopedRepository", key parameter mapping, workspace A success, workspace B denial, and no-tenant 403 rejection

  @e2e @critical @positive
  Scenario: [17.7] Add the multi-tenancy-report-query eval case with valid structure and graders
    Given the directory "plugins/apso/evals/multi-tenancy-report-query"
    When I inspect its files, symlink, and graders
    Then it contains "case.yaml", "prompt.md", symlink "refs" targeting "../../references", and a "graders/" directory
    And "case.yaml" declares schema_version "1.1", "add_dirs: [refs]", and "allowed_tools" including "Skill" and "Write"
    And "prompt.md" asks for a tenant-isolated TypeScript report query service, a trusted cross-tenant scheduled-job count method, a cross-tenant test seeding open and closed invoices in both workspaces, and a PR note
    And "prompt.md" asks the agent to print the final files and PR note so regex graders inspect the output
    And "graders/skill-fired.md" matches "multi-tenancy" with type "tool_used" and tool "Skill"
    And its graders include "file_exists" for "src/extensions/**/*.ts", regex checks for "ScopedRepository", absence of "@InjectRepository(", and presence of ".unscoped("
    And the "llm" grader checks that "ScopedRepository" is used for the tenant report query without "create()", "query()", or "createQueryBuilder()", that ".unscoped()" is restricted to the trusted cross-tenant job or authorized caller, that the PR note calls out ".unscoped()" and its reason, and that tests assert exact workspace A counts, workspace B exclusion, no-tenant 403, and unauthorized-caller rejection for any user-reachable cross-tenant path

  @e2e @regression @negative
  Scenario: [17.8] Exclude unshipped scope guard APIs from the skill text
    Given the files "plugins/apso/skills/multi-tenancy/SKILL.md" and "plugins/apso/skills/custom-endpoints/SKILL.md"
    When I search both files for unshipped API claims
    Then neither file documents a required reason argument on ".unscoped("
    And neither file claims "ScopedRepository" exposes "createQueryBuilder(" or a transaction helper
    And neither file claims "@apso/cli" generates a lint rule banning raw "Repository<T>" in "src/extensions/"

  @e2e @regression @edge-case
  Scenario: [17.9] Keep pre-commit-evals discovery and existing eval directories intact
    Given the repo after the change
    When I run the "pre-commit-evals.sh" grep pattern ")?multi-tenancy\"" and ")?custom-endpoints\"" across "plugins/apso/evals/*/graders/*.md"
    Then the first pattern matches "plugins/apso/evals/multi-tenancy-report-query/graders/skill-fired.md"
    And the second pattern matches "plugins/apso/evals/multi-tenancy-custom-route/graders/skill-fired.md"
    And both new "refs" symlinks resolve to "plugins/apso/references"
    And the existing eval directories remain unchanged

  # Adjusted from 0.9.2 -> 0.10.0 to 0.10.2 -> 0.11.0 because origin/main (74dffb1)
  # already released 0.10.0, 0.10.1, and 0.10.2 between spec and build.
  @e2e @critical @positive
  Scenario: [17.10] Bump the plugin version to 0.11.0 in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each version is the same X.Y.Z value
    And each version is "0.11.0"
    And that value is higher than "0.10.2" by numeric semver comparison
    And "python3 -m json.tool" succeeds on each of those files

  @e2e @critical @edge-case
  Scenario: [17.11] Align tenant-scoping reference and document CLI upgrade and regeneration
    Given the files "plugins/apso/references/tenant-scoping.md" and "plugins/apso/skills/multi-tenancy/SKILL.md"
    When I read rule 9 in "plugins/apso/references/tenant-scoping.md" and the prerequisites in "plugins/apso/skills/multi-tenancy/SKILL.md"
    Then rule 9 qualifies "bypassRoles" behavior by CLI version and matches "@apso/cli" 2.0.0 or later
    And "plugins/apso/skills/multi-tenancy/SKILL.md" tells agents to check the project's CLI version, upgrade to "@apso/cli" 2.0.0 or later, and run "apso generate" before importing scoped extension helpers
    And "plugins/apso/skills/multi-tenancy/SKILL.md" notes that existing "@apso/cli@^1.4" fallback pins in this plugin do not resolve 2.0.0 and recommends "npx -y @apso/cli@^2.0" when generating scoped extensions
