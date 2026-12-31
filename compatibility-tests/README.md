# Compatibility tests

Reproducible fixtures for checking `pitest-junit5-plugin` against JUnit 6 and
Spring Boot 4 with Maven and Gradle.

## Support status

`pitest-junit5-plugin` 1.2.3 is compatibility-tested with JUnit 6.1.3 and
Spring Boot 4.0.11 / 4.2.1 using PIT 1.31.1 on JDK 17 and JDK 25. Maven passes
without changes. Gradle projects using Spring's
`io.spring.dependency-management` plugin need `gradle-pitest-plugin` 1.20.0+
(the launcher detection fix from
[#404](https://github.com/szpak/gradle-pitest-plugin/pull/404), currently under
`1.20.0 - Unreleased`), or with 1.19.0 must add
`testRuntimeOnly 'org.junit.platform:junit-platform-launcher'` explicitly (or
set `addJUnitPlatformLauncher = false` and add it manually).

## Requirements

- JDK 17 and JDK 25
- Maven 3.10+ (or set `MAVEN_BIN` to a Maven executable)
- Python 3 (for XML report verification)
- Git and network access for the first dependency download

Set the JDK locations:

```bash
export JAVA_HOME_17=/path/to/jdk-17
export JAVA_HOME_25=/path/to/jdk-25
# Optional: use a non-default Maven
export MAVEN_BIN=/path/to/mvn
```

## Fixtures

- `maven/plain-junit6`: minimal JUnit 6 / PIT 1.31.1 fixture without Spring
- `maven/spring-boot4`: minimal Spring Boot 4 service with `@SpringBootTest`, parameterized by `spring-boot.version` and `pitest.junit5.plugin.version`
- `gradle/spring-boot4`: minimal Spring Boot 4 app on Gradle 9.9.4, parameterized by:
  - `pitestGradlePluginVersion` (default `1.19.0`)
  - `springBootVersion` (default `4.2.1`)
  - `junit5PluginVersion` (default `1.2.3`)
  - `useDependencyManagement` (default `false`)
  - `explicitLauncher` (default `true`)
  - `disableLauncherAutoAdd` (default `false`)

## Run the matrix

```bash
./compatibility-tests/run.sh
```

The script builds the local fork artifact as `1.2.3-junit6-spike`, ensures a
`gradle-pitest-plugin` master snapshot is in Maven Local, runs every scenario,
verifies PIT XML reports contain killed mutations, and writes logs plus
`summary.tsv` under `compatibility-tests/results/<timestamp>/`.

Expected failure scenarios check for the JUnit Platform launcher error text and
are reported as `PASS` only when that failure is reproduced.

To force a rebuild of the `gradle-pitest-plugin` snapshot:

```bash
REBUILD_GRADLE_SNAPSHOT=1 ./compatibility-tests/run.sh
```

Default fixture versions are the latest stable versions verified on
2026-12-31: Spring Boot 4.2.1, JUnit 6.1.3, PIT 1.31.1,
`pitest-junit5-plugin` 1.2.3, `gradle-pitest-plugin` 1.19.0, Gradle 9.9.4,
Maven 3.10.3, JDK 17.0.21.1+2, and JDK 25.0.5.1+2.

See `docs/pitest-junit6-spring-boot4-compatibility.md` for results and analysis.
