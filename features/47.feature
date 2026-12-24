@issue-47
Feature: Ship the eval cases in the @apso/skills npm package
  As a consumer of the @apso/skills npm package
  I want each eval case's prompt and graders in the published tarball
  So that I can read the eval cases at a pinned package version

  @api @critical @positive
  Scenario: [47.1] Include each eval case's prompt and graders in the packed tarball
    Given the repo after the change
    When I run "npm pack --dry-run --json" in "plugins/apso"
    Then the file list contains "evals/<case>/prompt.md" for each case that git tracks in "plugins/apso/evals"
    And the file list contains each "evals/<case>/graders/*.md" file that git tracks
    And the file list contains each file that git tracks with mode 100644 or 100755 under "plugins/apso/evals"

  @api @regression @positive
  Scenario: [47.2] Keep the skills and references folders in the packed tarball
    Given the repo after the change
    When I run "npm pack --dry-run --json" in "plugins/apso"
    Then the file list contains each file that git tracks under "plugins/apso/skills" and "plugins/apso/references"
    And the file list contains ".claude-plugin/plugin.json", ".cursor-plugin/plugin.json", ".mcp.json", "README.md" and "package.json"

  @api @regression @edge-case
  Scenario: [47.3] Leave each eval case's refs symlink out of the packed tarball
    Given git tracks at least one "plugins/apso/evals/<case>/refs" entry with mode 120000
    When I run "npm pack --dry-run --json" in "plugins/apso"
    Then no path in the file list starts with "evals/<case>/refs"

  @api @regression @edge-case
  Scenario: [47.4] Leave local eval results out of the packed tarball
    Given the file "evals/results/run-1/output.txt" exists in a copy of "plugins/apso" made with "cp -RP"
    When I run "npm pack --dry-run --json" in that copy
    Then no path in the file list starts with "evals/results/"
    And the file list contains "evals/billing-stripe/prompt.md"

  @api @critical @positive
  Scenario: [47.5] The plugin version is the same in every manifest
    Given the repo after the change
    When I read the version in "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json", "plugins/apso/package.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then the four versions are equal, match "X.Y.Z" and are "0.8.12" or later
    And "python3 -m json.tool" succeeds on each of those files
    And "sh scripts/check-versions.sh" exits 0 and prints only that version on stdout

  @api @regression @negative
  Scenario: [47.6] Fail the version check when the version files disagree
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where "plugins/apso/package.json" has version "99.99.99"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stderr contains "::error::" and "package.json=99.99.99"

  @api @regression @negative
  Scenario: [47.7] Fail the version check when only the Cursor manifest disagrees
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where "plugins/apso/.cursor-plugin/plugin.json" has version "99.99.99"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stderr contains "::error::"

  @api @regression @negative
  Scenario: [47.8] Fail the version check when all manifests share a version that is not X.Y.Z
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12-rc.1"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stderr contains "::error::"
