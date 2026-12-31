# Spring Boot 4 / JUnit 6 compatibility report

Date: 2026-12-31

Fork: `https://github.com/spanishkangaroo/pitest-junit5-plugin`

Branch: `spike/junit6-spring-boot4`

## Support status

**Verified:** `pitest-junit5-plugin` 1.2.3 supports JUnit 6.1.3 and Spring Boot
4.0.11 / 4.2.1 with PIT 1.31.1 on JDK 17 and JDK 25 in the tested Maven and
Gradle configurations. No production change to the plugin was required.

**Gradle fix:** the `io.spring.dependency-management` launcher-detection fix is
in `gradle-pitest-plugin` master as commit `0044adc` (referencing
[PR #404](https://github.com/szpak/gradle-pitest-plugin/pull/404)) and is
recorded in its `CHANGELOG.md` under `1.20.0 - Unreleased`. It is not part of
the latest `1.19.0` release; see the workaround below and issue
[#406](https://github.com/szpak/gradle-pitest-plugin/issues/406).

## Upstream contributions

- JUnit 6 documentation, Maven fixtures and CI:
  <https://github.com/pitest/pitest-junit5-plugin/pull/116>
- Gradle JUnit 6 / Spring Boot 4 regression test and documentation:
  <https://github.com/szpak/gradle-pitest-plugin/pull/408>
- Verification summary comment on issue #113:
  <https://github.com/pitest/pitest-junit5-plugin/issues/113#issuecomment-8255054573>

## Summary

`pitest-junit5-plugin` 1.2.3 works with JUnit 6.1.3 and Spring Boot 4 under
Maven when paired with PIT 1.31.1. No production change to the plugin was
needed for the scenarios tested here.

For Gradle, the picture depends on `gradle-pitest-plugin`:

- `gradle-pitest-plugin` 1.19.0 works with Spring Boot 4 when the BOM is
  imported with Gradle's `platform(...)`, and works with Spring's
  `io.spring.dependency-management` plugin when the JUnit Platform launcher is
  declared explicitly.
- `gradle-pitest-plugin` 1.19.0 **fails** when `io.spring.dependency-management`
  is used and the launcher is left to automatic addition. The failure happens
  in Gradle's `:test` task before PIT runs: `Failed to load JUnit Platform ...
  including the JUnit Platform launcher`.
- The `gradle-pitest-plugin` master snapshot (`1.19.1-SNAPSHOT`, containing the
  fix recorded as commit `0044adc` / changelog entry under 1.20.0) fixes that
  automatic launcher resolution and passes both with `dependency-management`
  and with Gradle platform BOMs, with and without an explicit launcher.

So the practical answer is: **JUnit 6/Spring Boot 4 works in the tested Maven
and Gradle configurations today, but the Gradle 1.19.0 release has a real
managed-version launcher gap that the unreleased 1.20.0 fixes.**

## Environment

The full matrix was rerun on 2026-12-31 with the latest stable releases
available at that time (pre-release/milestone versions excluded).

- OS: Linux x86_64 (WSL2)
- JDKs: Temurin 17.0.21.1+2 and 25.0.5.1+2 (latest GA patches)
- Maven: 3.10.3 (latest stable; 4.0.0-rc excluded)
- Gradle: 9.9.4 (current stable, wrapper)
- Spring Boot: 4.2.1 (latest stable); 4.0.11 (latest 4.0.x) as compatibility matrix
- JUnit: 6.1.3 (latest stable; 6.2.0-M1 excluded as milestone)
- PIT: 1.31.1 (latest stable)
- `pitest-junit5-plugin`: 1.2.3 (latest stable) and local fork build
  `1.2.3-junit6-spike`
- `gradle-pitest-plugin`: 1.19.0 (latest stable) and master snapshot
  `1.19.1-SNAPSHOT`
- Spring dependency-management Gradle plugin: 1.1.7 (latest stable)
- Maven Surefire: 3.7.0; Maven Compiler: 3.16.0 (latest stable 3.x)

The full runner completed 29 scenarios with all scenarios matching
expectations: 26 expected-pass scenarios passed and 3 expected-failure
Gradle scenarios reproduced their failures (two for Spring Boot 4.2.1 and one
for Spring Boot 4.0.11).

## Fixture design

All fixtures are minimal services with boundary and validation logic. Each test
suite asserts the behavior so PIT can kill mutants, and `verify_pit_report.py`
requires at least one killed mutation in `mutations.xml`.

- Maven plain JUnit 6: `compatibility-tests/maven/plain-junit6`
- Maven Spring Boot 4: `compatibility-tests/maven/spring-boot4`
- Gradle Spring Boot 4: `compatibility-tests/gradle/spring-boot4`

Each passing Maven and Gradle fixture run in this environment produced
`7/7` killed mutations and `100%` line coverage on the mutated service.

## Maven results

All Maven scenarios below passed on both JDK 17 and JDK 25, with released
`pitest-junit5-plugin` 1.2.3 unless noted.

| Fixture | JDK | Spring Boot | JUnit | PIT | Plugin | Result |
| --- | --- | --- | --- | --- | --- | --- |
| plain-junit6 | 17 | n/a | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| plain-junit6 | 25 | n/a | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| spring-boot4 | 17 | 4.0.11 | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| spring-boot4 | 25 | 4.0.11 | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| spring-boot4 | 17 | 4.2.1 | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| spring-boot4 | 25 | 4.2.1 | 6.1.3 | 1.31.1 | 1.2.3 | PASS, 7/7 killed |
| spring-boot4 | 17 | 4.2.1 | 6.1.3 | 1.31.1 | 1.2.3-junit6-spike | PASS, 7/7 killed |
| spring-boot4 | 25 | 4.2.1 | 6.1.3 | 1.31.1 | 1.2.3-junit6-spike | PASS, 7/7 killed |

The fork artifact was built with `-Drevision=1.2.3-junit6-spike` and installed
locally. It behaved the same as the released 1.2.3 artifact.

### Plugin baseline build note

With Maven 3.10.3, `mvn -B verify` in the plugin repository passes on JDK 17
(64 tests). On JDK 25 the existing test build fails in `gmavenplus-plugin`
while generating Groovy test stubs with `Unsupported class file major version
69`. This is a test tooling/Groovy limitation in the upstream build, not a
JUnit 6 runtime failure. The compatibility fixtures themselves compile and run
on JDK 25 with the same Maven 3.10.3 toolchain.

## Gradle results

Common configuration: Gradle 9.9.4, Spring Boot 4.2.1 unless noted, JUnit 6.1.3,
PIT 1.31.1, `pitest-junit5-plugin` 1.2.3 unless noted.

"BOM" means `platform("org.springframework.boot:spring-boot-dependencies:...")`.
"DM" means Spring's `io.spring.dependency-management` plugin importing the
Spring Boot BOM. "Explicit launcher" means the fixture adds
`testRuntimeOnly 'org.junit.platform:junit-platform-launcher'`.

| Gradle plugin | BOM mode | Launcher | JDK 17 | JDK 25 |
| --- | --- | --- | --- | --- |
| 1.19.0 | BOM | explicit | PASS, 7/7 | PASS, 7/7 |
| 1.19.0 | BOM | automatic | PASS, 7/7 | PASS, 7/7 |
| 1.19.0 | DM | explicit | PASS, 7/7 | PASS, 7/7 |
| 1.19.0 | DM + `addJUnitPlatformLauncher=false` | explicit | PASS, 7/7 | PASS, 7/7 |
| 1.19.0 | DM | automatic | **FAIL**: `Failed to load JUnit Platform ... launcher` in `:test` | **FAIL**: same |
| 1.19.1-SNAPSHOT | DM | automatic | PASS, 7/7 | PASS, 7/7 |
| 1.19.1-SNAPSHOT | BOM | automatic | PASS, 7/7 | PASS, 7/7 |
| 1.19.1-SNAPSHOT | DM | automatic, fork plugin build | PASS, 7/7 | PASS, 7/7 |
| 1.19.0 | BOM | explicit, fork plugin build | PASS, 7/7 | PASS, 7/7 |

Spring Boot 4.0.11 was also checked on JDK 17 for the Gradle fixture:

| Gradle plugin | BOM mode | Launcher | Result |
| --- | --- | --- | --- |
| 1.19.0 | BOM | explicit | PASS, 7/7 |
| 1.19.0 | DM | automatic | **FAIL**: missing JUnit Platform launcher |
| 1.19.1-SNAPSHOT | DM | automatic | PASS, 7/7 |

### Workarounds for Gradle 1.19.0 + DM

Either of these works:

1. Add the launcher explicitly:
   ```groovy
   dependencies {
       testRuntimeOnly 'org.junit.platform:junit-platform-launcher'
   }
   ```
2. Disable automatic launcher addition and add the launcher manually:
   ```groovy
   pitest {
       addJUnitPlatformLauncher = false
   }
   dependencies {
       testRuntimeOnly 'org.junit.platform:junit-platform-launcher'
   }
   ```

## Findings and interpretation

1. **The JUnit 6 compatibility issue is in launcher/runtime resolution, not in
   the core JUnit 5 test engine adapter.** The plugin's main sources are no
   longer shading the JUnit Platform (removed in 2023), and the PIT 1.31.1 +
   plugin 1.2.3 combination successfully discovers and runs JUnit 6.1.3 tests
   in both Maven and Gradle once the correct launcher is on PIT's classpath.

2. **Maven's `pitest-maven` resolution works with Spring Boot 4 in this
   matrix.** `mvn verify` + `mutationCoverage` executed JUnit 6 Spring tests
   and produced 7/7 killed mutations. No `SpringBootTest`/JUnit 6 failure was
   observed.

3. **Gradle 1.19.0 regression:** `gradle-pitest-plugin` 1.19.0 detects JUnit
   platform versions from a detached configuration. Spring's
   `io.spring.dependency-management` plugin applies managed versions through
   configuration hooks that the detached configuration does not see. With the
   fixture's versionless dependencies and automatic launcher addition, the
   plugin fails to add a launcher, and Gradle 9.9.4's `:test` task fails before
   PIT with `Failed to load JUnit Platform`. The exact failure differs from the
   `NoSuchMethodError` mismatch text in the original #404 report, but the
   underlying managed-version detection problem is the same; the master
   snapshot fixes the tested case.

4. **The master `gradle-pitest-plugin` snapshot resolves the tested gap.**
   Building `szpak/gradle-pitest-plugin` master produced version
   `1.19.1-SNAPSHOT` from commit `0044adc` ("Apply Spring's
   dependency-management managed versions when detecting ... (#404)"). With
   that snapshot, the DM + automatic-launcher scenario passes on both JDK 17
   and JDK 25 without a workaround.

5. **No new production change is justified by this spike.** The JUnit 5 plugin
   itself worked against JUnit 6.1.3 in every passing fixture. The actionable
   upstream work is regression coverage in `pitest-junit5-plugin` and release
   of the already-present `gradle-pitest-plugin` 1.20.0 fix.

## Upstream open issues / PR review

Reviewed on 2026-12-31 through GitHub API. Counts at that time:

- `pitest/pitest-junit5-plugin`: 29 open issues, 3 open PRs
- `szpak/gradle-pitest-plugin`: 46 open issues, 8 open PRs

### `pitest-junit5-plugin` — relevant open issues

- **#113** — “Support JUnit Platform 6.0.x (unified versioning from JUnit 6)”:
  the only JUnit 6-specific issue; open. PR #114 attempted a JUnit Platform 6
  bump but was closed unmerged because the maintainer requested proof of a
  human-verified reproduction and asked for a minimal project. Comments report
  success with a JUnit 6.1.3 + PIT 1.30.1 + Gradle plugin 1.19.0 combination.
- **#108** — `NoSuchMethodError` in `ReflectionUtils.returnsPrimitiveVoid`
  (JUnit Platform version mismatch class of error); not reproduced by this
  fixture matrix.
- **#105** — plugin crashes when `junit-jupiter-engine` is not explicitly
  declared; not triggered by the Spring Boot starter/test setup here.
- **#102** — no failure information during pre-scan; **#87/#85** — test-unit
  granularity / suite support; **#73** — parallel JUnit 5 execution; **#69**
  — parameterized tests with `@MethodSource`; **#53** — zero tests in Kotlin;
  **#49/#44/#32/#30/#28/#14/#8** — older discovery, classpath, temp-dir and
  version-compatibility reports.
- Open PRs **#93** and **#91** (Spock/test serialization, open since 2023) and
  **#15** (2018 WIP) are unrelated to JUnit 6.
- The repository's CI still lists JDK 11/16-ea and builds tests against
  JUnit 5.9.2; there is no JUnit 6 CI profile.

### `gradle-pitest-plugin` — relevant open issues / PRs

- **#404** (fix applied on master as commit `0044adc`; changelog entry under
  `1.20.0 - Unreleased`) — apply Spring dependency-management managed versions
  during launcher detection. This is the fix validated by the snapshot rows
  above.
- **#406** — request to release `1.20.0` with the Gradle 9 deprecation fix.
- **#396** — setting `junit5PluginVersion` causes tests to never complete in a
  user project (maintainer noted plugins were incorrectly placed on
  `testImplementation`); not reproduced in the minimal fixtures.
- **#338 / #301** — Pitest task using Gradle launch JVM instead of project
  toolchain; direct toolchain interactions are not exercised by the fixture.
- **#363 / #334** — version resolution for `junit5PluginVersion` and keeping
  versions out of build files; our fixture parameterizes versions explicitly.
- **#244** — `pitestVersion` seemingly ignored in Kotlin DSL in older
  versions; not hit with Groovy DSL + current snapshots.
- **#402 / #407 / #394 / #386** — Gradle 9 / JDK 27 / configuration-cache and
  deprecation issues; PR #401 is an open PoC for Gradle 9.4/JDK 25
  compatibility.
- Open PRs #405 (project isolation), #403 (output noise), #401, #348, #297,
  #284, #268, #71 are not part of the JUnit 6 launcher fix.

## Reproduction

```bash
export JAVA_HOME_17=/path/to/jdk-17
export JAVA_HOME_25=/path/to/jdk-25
./compatibility-tests/run.sh
```

The runner:

1. Builds local `pitest-junit5-plugin` version `1.2.3-junit6-spike`.
2. Ensures `/tmp/opencode/gradle-pitest-plugin-master` is cloned/published as
   `1.19.1-SNAPSHOT` when not already in Maven Local.
3. Runs the Maven and Gradle matrices with JDK 17 and JDK 25.
4. Verifies `mutations.xml` has killed mutations for each expected-pass case.
5. Verifies the two expected Gradle 1.19.0 DM/automatic-launcher failures
   contain the expected launcher error.

Logs and `summary.tsv` are written under
`compatibility-tests/results/<timestamp>/`.

## Limitations / next steps

- Fixtures are minimal services, not web/testcontainers/full Spring context
  suites; broader Spring Boot 4 features may expose additional issues.
- Only Linux was tested.
- The exact `NoSuchMethodError` text from #108 and #113's 0% coverage report
  were not reproduced; the observed failure is the missing-launcher form on
  Gradle 1.19.0.
- Recommended upstream follow-ups (not implemented in this fork phase):
  add JUnit 6.1.3 profiles to `pitest-junit5-plugin` CI, attach the committed
  reproducer to issue #113, and request release of `gradle-pitest-plugin`
  1.20.0 so users do not need the launcher workaround.
