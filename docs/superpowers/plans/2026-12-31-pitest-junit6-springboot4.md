# Pitest JUnit 6 + Spring Boot 4 Compatibility Spike Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce reproducible compatibility fixtures and evidence for `pitest-junit5-plugin` with Spring Boot 4 / JUnit 6, Maven and Gradle, including released and snapshot `gradle-pitest-plugin` behavior.

**Architecture:** Add self-contained fixture projects under `compatibility-tests/` in the `spanishkangaroo/pitest-junit5-plugin` fork. Each fixture is a small mutation-testable service with JUnit 6 tests; a Python verifier asserts PIT XML reports contain killed mutations, and a shell runner executes the matrix and records results. Findings go into a markdown report. No production plugin changes, upstream PRs, or artifact publishing.

**Tech Stack:** Maven 3.9.14, Gradle 9.9.4 wrapper (Groovy DSL), JDK 17 and 25, Spring Boot 4.0.11 / 4.2.1, JUnit 6.1.3, PIT 1.31.1, `pitest-junit5-plugin` 1.2.3 + local fork build, `gradle-pitest-plugin` 1.19.0 + local master snapshot.

**Spec:** Approved design in conversation on 2026-12-31 (evidence-first spike + regression tests; committed fixtures; no upstream fix).

## Global Constraints

- Work only in `/home/javiervazquez/dev/pitest-junit5-plugin` on branch `spike/junit6-spring-boot4`.
- `origin` is `spanishkangaroo/pitest-junit5-plugin`; `upstream` is `pitest/pitest-junit5-plugin`.
- Do not modify plugin production code in this phase.
- Do not publish artifacts or open upstream PRs.
- All committed fixtures must be self-contained and avoid personal absolute paths.
- Never log credentials or secrets.

---

### Task 1: Baseline build and compatibility workspace scaffolding

**Files:**
- Modify: `.gitignore`
- Create: `compatibility-tests/verify_pit_report.py`

- [ ] **Step 1: Verify baseline plugin build on JDK 17 and JDK 25**

Run:
```bash
JAVA_HOME="$HOME/.asdf/installs/java/temurin-17.0.19+10" PATH="$HOME/.asdf/installs/java/temurin-17.0.19+10/bin:$PATH" mvn -B verify
JAVA_HOME="$HOME/.asdf/installs/java/temurin-25.0.2+10.0.LTS" PATH="$HOME/.asdf/installs/java/temurin-25.0.2+10.0.LTS/bin:$PATH" mvn -B verify
```
Expected: both builds pass. If JDK 25 fails due to old test tooling, record the exact failure and continue using JDK 17 as baseline.

- [ ] **Step 2: Ignore fixture build outputs and result logs**

Append to `.gitignore`:
```gitignore
### Compatibility test fixtures ###
compatibility-tests/**/target/
compatibility-tests/**/build/
compatibility-tests/**/.gradle/
compatibility-tests/results/
```

- [ ] **Step 3: Add the PIT report verifier**

Create `compatibility-tests/verify_pit_report.py`:
```python
#!/usr/bin/env python3
import sys
import xml.etree.ElementTree as ET

if len(sys.argv) != 2:
    raise SystemExit("usage: verify_pit_report.py <mutations.xml>")

path = sys.argv[1]
root = ET.parse(path).getroot()
mutations = root.findall(".//mutation")
if not mutations:
    raise SystemExit(f"FAIL: no mutations found in {path}")

killed = [
    mutation for mutation in mutations
    if mutation.attrib.get("detected") == "true"
    or mutation.attrib.get("status") == "KILLED"
]
if not killed:
    raise SystemExit(
        f"FAIL: 0/{len(mutations)} mutations killed in {path} "
        "(PIT likely ran no tests or had no coverage)"
    )

print(f"PASS: {len(killed)}/{len(mutations)} mutations killed in {path}")
```

- [ ] **Step 4: Make verifier executable and commit**

Run:
```bash
chmod +x compatibility-tests/verify_pit_report.py
git add .gitignore compatibility-tests/verify_pit_report.py
git commit -m "chore: scaffold JUnit 6 compatibility test harness"
```

### Task 2: Plain JUnit 6 Maven fixture

**Files:**
- Create: `compatibility-tests/maven/plain-junit6/pom.xml`
- Create: `compatibility-tests/maven/plain-junit6/src/main/java/es/cuadril/pitest/compat/plain/DiscountCalculator.java`
- Create: `compatibility-tests/maven/plain-junit6/src/test/java/es/cuadril/pitest/compat/plain/DiscountCalculatorTest.java`

- [ ] **Step 1: Create fixture `pom.xml`**

Properties:
```xml
<properties>
  <maven.compiler.release>17</maven.compiler.release>
  <project.build.sourceEncoding>UTF-8</project.build.sourceEncoding>
  <junit.version>6.1.3</junit.version>
  <pitest.version>1.31.1</pitest.version>
  <pitest.junit5.plugin.version>1.2.3</pitest.junit5.plugin.version>
</properties>
```
Use `junit-bom` import in `dependencyManagement`, test dependencies `org.junit.jupiter:junit-jupiter` and `org.junit.platform:junit-platform-launcher`, `maven-compiler-plugin:3.16.0`, `maven-surefire-plugin:3.7.0`, and `pitest-maven` with dependency on `pitest-junit5-plugin:${pitest.junit5.plugin.version}`. PIT configuration: XML + HTML output, `timestampedReports=false`, `mutationThreshold=60`, `failWhenNoMutations=true`, target class/test package `es.cuadril.pitest.compat.plain.*`.

- [ ] **Step 2: Create source and test**

`DiscountCalculator`:
```java
package es.cuadril.pitest.compat.plain;

public final class DiscountCalculator {
    public int apply(int total) {
        if (total < 0) {
            throw new IllegalArgumentException("total must not be negative");
        }
        if (total > 100) {
            return total - 10;
        }
        return total;
    }
}
```
`DiscountCalculatorTest` covers `-1` (throws), `0`, `100`, and `101` -> `91` using JUnit Jupiter 6 APIs.

- [ ] **Step 3: Run against released plugin on JDK 17 and JDK 25**

Run:
```bash
JAVA_HOME="$HOME/.asdf/installs/java/temurin-17.0.19+10" PATH="$JAVA_HOME/bin:$PATH" mvn -B -f compatibility-tests/maven/plain-junit6/pom.xml verify org.pitest:pitest-maven:mutationCoverage
python3 compatibility-tests/verify_pit_report.py compatibility-tests/maven/plain-junit6/target/pit-reports/mutations.xml
```
Repeat with JDK 25. Expected: build passes and verifier prints killed mutations > 0.

- [ ] **Step 4: Commit**

```bash
git add compatibility-tests/maven/plain-junit6
git commit -m "test: add plain JUnit 6 Maven compatibility fixture"
```

### Task 3: Spring Boot 4 Maven fixture and fork-artifact check

**Files:**
- Create: `compatibility-tests/maven/spring-boot4/pom.xml`
- Create: `compatibility-tests/maven/spring-boot4/src/main/java/es/cuadril/pitest/compat/springboot/Application.java`
- Create: `compatibility-tests/maven/spring-boot4/src/main/java/es/cuadril/pitest/compat/springboot/DiscountService.java`
- Create: `compatibility-tests/maven/spring-boot4/src/test/java/es/cuadril/pitest/compat/springboot/DiscountServiceTest.java`

- [ ] **Step 1: Create parameterized Spring Boot 4 POM**

Use `spring-boot-dependencies` BOM import with property `spring-boot.version` default `4.2.1`; dependencies `spring-boot-starter`, `spring-boot-starter-test` (test), `junit-platform-launcher` (test); compiler 3.16.0, surefire 3.7.0; PIT config with properties `pitest.version` and `pitest.junit5.plugin.version`, target package `es.cuadril.pitest.compat.springboot.DiscountService`, XML + HTML report, threshold 60.

- [ ] **Step 2: Create Spring Boot application/service/test**

`Application` is `@SpringBootApplication`; `DiscountService` is `@Service` with the same `apply` logic; test is `@SpringBootTest` injecting the service and testing negative/zero/boundary/above-boundary cases.

- [ ] **Step 3: Test Spring Boot 4.0.11 and 4.2.1 with released plugin**

Run for each version and JDK 17 / 25:
```bash
mvn -B -f compatibility-tests/maven/spring-boot4/pom.xml \
  -Dspring-boot.version=4.2.1 \
  -Dpitest.junit5.plugin.version=1.2.3 \
  verify
mvn -B -f compatibility-tests/maven/spring-boot4/pom.xml \
  -Dspring-boot.version=4.2.1 \
  -Dpitest.junit5.plugin.version=1.2.3 \
  org.pitest:pitest-maven:mutationCoverage
python3 compatibility-tests/verify_pit_report.py \
  compatibility-tests/maven/spring-boot4/target/pit-reports/mutations.xml
```
Repeat with `-Dspring-boot.version=4.0.11`.

- [ ] **Step 4: Build and test local fork artifact**

Run:
```bash
mvn -B -DskipTests -Drevision=1.2.3-junit6-spike install
mvn -B -f compatibility-tests/maven/spring-boot4/pom.xml \
  -Dspring-boot.version=4.2.1 \
  -Dpitest.junit5.plugin.version=1.2.3-junit6-spike \
  verify org.pitest:pitest-maven:mutationCoverage
python3 compatibility-tests/verify_pit_report.py \
  compatibility-tests/maven/spring-boot4/target/pit-reports/mutations.xml
```
Expected: local fork artifact behaves same as released 1.2.3.

- [ ] **Step 5: Commit**

```bash
git add compatibility-tests/maven/spring-boot4
git commit -m "test: add Spring Boot 4 Maven compatibility fixture"
```

### Task 4: Gradle Spring Boot 4 fixture with Gradle 9.9.4

**Files:**
- Create: `compatibility-tests/gradle/spring-boot4/build.gradle`
- Create: `compatibility-tests/gradle/spring-boot4/settings.gradle`
- Create: `compatibility-tests/gradle/spring-boot4/gradle/wrapper/gradle-wrapper.properties`
- Create: `compatibility-tests/gradle/spring-boot4/gradlew`
- Create: `compatibility-tests/gradle/spring-boot4/gradlew.bat`
- Create: `compatibility-tests/gradle/spring-boot4/src/main/java/es/cuadril/pitest/compat/gradle/Application.java`
- Create: `compatibility-tests/gradle/spring-boot4/src/main/java/es/cuadril/pitest/compat/gradle/DiscountService.java`
- Create: `compatibility-tests/gradle/spring-boot4/src/test/java/es/cuadril/pitest/compat/gradle/DiscountServiceTest.java`

- [ ] **Step 1: Create Gradle fixture files**

Use Groovy DSL `build.gradle` with `buildscript` classpath dependencies controlled by `-P` properties:
- `pitestGradlePluginVersion` default `1.19.0`
- `springBootVersion` default `4.2.1`
- `junit5PluginVersion` default `1.2.3`
- `useDependencyManagement` default `false`
- `disableLauncherAutoAdd` default `false`

Resolve plugin from `mavenLocal()`, `gradlePluginPortal()`, `mavenCentral()`. Apply `java` and `info.solidsoft.pitest`. When `useDependencyManagement=true`, apply `io.spring.dependency-management` (classpath `io.spring.gradle:dependency-management-plugin:1.1.7`) and import `spring-boot-dependencies`; otherwise add `platform("org.springframework.boot:spring-boot-dependencies:$springBootVersion")` to implementation and testImplementation. Add `spring-boot-starter`, `spring-boot-starter-test`, `testRuntimeOnly("org.junit.platform:junit-platform-launcher")`. Configure PIT: `pitestVersion = "1.31.1"`, `junit5PluginVersion`, `targetClasses`, `targetTests`, XML + HTML, `timestampedReports = false`, `mutationThreshold = 60`, `threads = 2`, and conditionally `addJUnitPlatformLauncher = false`.

- [ ] **Step 2: Add source/test and generate wrapper**

Reuse the Spring Boot service/test code in package `es.cuadril.pitest.compat.gradle`. Download Gradle 9.9.4 into `/tmp/opencode/gradle-9.9.4`, run `gradle wrapper --gradle-version 9.9.4 --distribution-type bin` inside the fixture, and ensure `./gradlew --version` reports 9.9.4.

- [ ] **Step 3: Run released Gradle plugin baseline**

Run:
```bash
cd compatibility-tests/gradle/spring-boot4
JAVA_HOME="$HOME/.asdf/installs/java/temurin-17.0.19+10" PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon clean test pitest
python3 ../../verify_pit_report.py build/reports/pitest/mutations.xml
```
Repeat on JDK 25. Expected: passes with standard BOM and released 1.19.0.

- [ ] **Step 4: Commit wrapper and fixture**

```bash
git add compatibility-tests/gradle/spring-boot4
git commit -m "test: add Spring Boot 4 Gradle compatibility fixture"
```

### Task 5: Gradle plugin snapshot matrix and workarounds

**Files:** none committed from `gradle-pitest-plugin`; temporary clone only.

- [ ] **Step 1: Build gradle-pitest-plugin master snapshot locally**

Clone `https://github.com/szpak/gradle-pitest-plugin.git` into `/tmp/opencode/gradle-pitest-plugin-master`. Determine its version
```bash
./gradlew -q currentVersion
```
and publish to Maven local:
```bash
./gradlew publishToMavenLocal -x test -PskipSigning
```
Record the exact snapshot version (expected `1.19.1-SNAPSHOT`).

- [ ] **Step 2: Run Gradle matrix**

For each JDK (17, 25), run:
1. `-PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=false` -> expect pass.
2. `-PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=true` -> capture result (expected known launcher mismatch).
3. `-PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=true -PdisableLauncherAutoAdd=true` -> expect workaround pass.
4. `-PpitestGradlePluginVersion=<snapshot> -PuseDependencyManagement=true` -> expect fix pass.
5. `-PpitestGradlePluginVersion=<snapshot> -PuseDependencyManagement=false` -> expect pass.

For every passing/expected-pass run, run verifier on `build/reports/pitest/mutations.xml`. For expected failures, capture the exact error/exit code in logs.

- [ ] **Step 3: Record local path note**

Do not commit any generated snapshot jars or `gradle-pitest-plugin` clone. The findings doc must state the snapshot version and how to reproduce it.

### Task 6: Unified runner, findings report, and final verification

**Files:**
- Create: `compatibility-tests/run.sh`
- Create: `compatibility-tests/README.md`
- Create: `docs/pitest-junit6-spring-boot4-compatibility.md`

- [ ] **Step 1: Implement `run.sh`**

Use environment variables `JAVA_HOME_17` and `JAVA_HOME_25` (fail with clear message if unset). Run the Maven and Gradle scenarios, log each to `compatibility-tests/results/<timestamp>/`, verify PIT XML reports, and print a summary table. Exit non-zero if an expected-pass scenario fails; support explicit expected-failure scenarios only where documented from observed evidence.

- [ ] **Step 2: Write report**

Document:
- Versions and environment
- Results matrix for Maven and Gradle, JDK 17/25, Spring Boot 4.0.11/4.2.1, JUnit 6.1.3
- Released plugin results, local fork artifact result, Gradle 1.19.0 vs master snapshot results
- Root-cause interpretation tied to upstream issues (#113, #108, #105, gradle-pitest-plugin #404/#396/#406)
- Exact reproduction commands and workarounds
- Open questions / recommended next step (e.g. upstream fix / PR) without implementing it

- [ ] **Step 3: Run full matrix and final checks**

Run:
```bash
compatibility-tests/run.sh
git diff --check
git status --short
```
Confirm all expected-pass scenarios pass and expected-failure evidence matches findings.

- [ ] **Step 4: Commit and push fork branch**

```bash
git add compatibility-tests docs/pitest-junit6-spring-boot4-compatibility.md
git commit -m "test: document Spring Boot 4 and JUnit 6 compatibility matrix"
git push -u origin spike/junit6-spring-boot4
```
