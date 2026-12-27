@issue-50
Feature: Preserve trailing newlines when checking manifest versions
  As a maintainer of the apso plugin
  I want scripts/check-versions.sh to keep trailing newlines during capture
  So that malformed or unequal manifest versions fail the check

  @api @smoke @positive
  Scenario: [50.1] Accept matching valid X.Y.Z versions in all four manifests
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.10.2"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 0
    And its stdout is "0.10.2\n"
    And its stderr is empty

  @api @critical @negative
  Scenario: [50.2] Reject four manifests that share a version with a trailing newline
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12\n"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stdout is empty
    And its stderr contains "::error::" and "is not valid semver (X.Y.Z)"

  @api @critical @negative
  Scenario: [50.3] Reject one manifest that differs only by a trailing newline
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12"
    When I set only one manifest to "0.8.12\n" and run the copied "scripts/check-versions.sh" for each of "plugins/apso/package.json", "plugins/apso/.claude-plugin/plugin.json", "plugins/apso/.cursor-plugin/plugin.json" and the "apso" entry of ".claude-plugin/marketplace.json"
    Then each of the four runs exits 1
    And each run has empty stdout
    And each run has stderr containing "::error::" and "must agree"

  @api @regression @edge-case
  Scenario: [50.4] Reject four manifests that share a version with two trailing newlines
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12\n\n"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stdout is empty
    And its stderr contains "::error::" and "is not valid semver (X.Y.Z)"

  @api @regression @edge-case
  Scenario: [50.5] Reject four manifests that share a version with trailing CRLF
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12\r\n"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stdout is empty
    And its stderr contains "::error::" and "is not valid semver (X.Y.Z)"

  @api @regression @edge-case
  Scenario: [50.6] Reject four manifests that share a version ending in the suffix x
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12x"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stdout is empty
    And its stderr contains "::error::" and "is not valid semver (X.Y.Z)"

  @api @regression @edge-case
  Scenario: [50.7] Reject four manifests that share a version ending in newline and x
    Given a temp copy of "scripts/check-versions.sh" and the four manifests where each version is "0.8.12\nx"
    When I run the copied "scripts/check-versions.sh"
    Then it exits 1
    And its stdout is empty
    And its stderr contains "::error::" and "is not valid semver (X.Y.Z)"

  @api @regression @positive
  Scenario: [50.8] Run features/50.test.mjs in the plugin-release-guard workflow
    Given the file ".github/workflows/plugin-release-guard.yml"
    When I read the steps in the "release-guard" job
    Then a step runs "node --test features/50.test.mjs" after "actions/setup-node@v4"
