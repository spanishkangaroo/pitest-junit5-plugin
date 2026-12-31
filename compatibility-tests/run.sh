#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$ROOT/.." && pwd)"

JAVA17="${JAVA_HOME_17:-}"
JAVA25="${JAVA_HOME_25:-}"
MAVEN_BIN="${MAVEN_BIN:-mvn}"

if [[ ! -x "$JAVA17/bin/java" || ! -x "$JAVA25/bin/java" ]]; then
    echo "JAVA_HOME_17 and JAVA_HOME_25 must point to JDK 17 and JDK 25 installations." >&2
    exit 2
fi

FORK_PLUGIN_VERSION="${FORK_PLUGIN_VERSION:-1.2.3-junit6-spike}"
GRADLE_PLUGIN_SNAPSHOT_VERSION="${GRADLE_PLUGIN_SNAPSHOT_VERSION:-1.19.1-SNAPSHOT}"
GRADLE_PLUGIN_CLONE_DIR="${GRADLE_PLUGIN_CLONE_DIR:-/tmp/opencode/gradle-pitest-plugin-master}"

RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)"
RESULTS_DIR="$ROOT/results/$RUN_ID"
SUMMARY="$RESULTS_DIR/summary.tsv"
mkdir -p "$RESULTS_DIR"
printf 'scenario\texpectation\texit\tresult\tdetails\n' > "$SUMMARY"

FAILURES=0

java_home_for() {
    case "$1" in
        17) printf '%s\n' "$JAVA17" ;;
        25) printf '%s\n' "$JAVA25" ;;
        *) echo "unsupported JDK label: $1" >&2; exit 2 ;;
    esac
}

with_java() {
    local java_home="$1"
    shift
    (
        export JAVA_HOME="$java_home"
        export PATH="$java_home/bin:$PATH"
        "$@"
    )
}

record() {
    local scenario="$1" expectation="$2" exit_code="$3" result="$4" details="$5"
    printf '%s\t%s\t%s\t%s\t%s\n' "$scenario" "$expectation" "$exit_code" "$result" "$details" >> "$SUMMARY"
}

run_expect_pass() {
    local scenario="$1" jdk="$2" report="$3"
    shift 3
    local log="$RESULTS_DIR/$scenario.log"
    local verify_log="$RESULTS_DIR/$scenario.verify.txt"
    local java_home
    java_home="$(java_home_for "$jdk")"

    with_java "$java_home" "$@" > "$log" 2>&1
    local exit_code=$?
    local result="PASS" details=""

    if [[ $exit_code -ne 0 ]]; then
        result="FAIL"
        details="command failed with exit $exit_code (see $scenario.log)"
        FAILURES=$((FAILURES + 1))
    elif ! python3 "$ROOT/verify_pit_report.py" "$report" > "$verify_log" 2>&1; then
        result="FAIL"
        details="PIT report verification failed: $(tr '\n' ' ' < "$verify_log")"
        FAILURES=$((FAILURES + 1))
    else
        details="$(cat "$verify_log")"
    fi

    record "$scenario" "pass" "$exit_code" "$result" "$details"
    printf '[%s] %s: %s\n' "$result" "$scenario" "$details"
}

run_expect_failure() {
    local scenario="$1" jdk="$2" pattern="$3"
    shift 3
    local log="$RESULTS_DIR/$scenario.log"
    local java_home
    java_home="$(java_home_for "$jdk")"

    with_java "$java_home" "$@" > "$log" 2>&1
    local exit_code=$?
    local result="PASS" details=""

    if [[ $exit_code -ne 0 ]] && grep -qF "$pattern" "$log"; then
        details="reproduced expected failure"
    else
        result="FAIL"
        details="expected non-zero exit containing '$pattern' (exit=$exit_code)"
        FAILURES=$((FAILURES + 1))
    fi

    record "$scenario" "fail" "$exit_code" "$result" "$details"
    printf '[%s] %s: %s\n' "$result" "$scenario" "$details"
}

echo "Building local pitest-junit5-plugin artifact $FORK_PLUGIN_VERSION with JDK 17..."
with_java "$JAVA17" "$MAVEN_BIN" -B -DskipTests -Drevision="$FORK_PLUGIN_VERSION" \
    -f "$REPO_ROOT/pom.xml" install > "$RESULTS_DIR/setup-fork-plugin.log" 2>&1
if [[ $? -ne 0 ]]; then
    echo "Failed to build local fork artifact; see $RESULTS_DIR/setup-fork-plugin.log" >&2
    exit 1
fi

SNAPSHOT_JAR="$HOME/.m2/repository/info/solidsoft/gradle/pitest/gradle-pitest-plugin/$GRADLE_PLUGIN_SNAPSHOT_VERSION/gradle-pitest-plugin-$GRADLE_PLUGIN_SNAPSHOT_VERSION.jar"
if [[ ! -f "$SNAPSHOT_JAR" || "${REBUILD_GRADLE_SNAPSHOT:-0}" == "1" ]]; then
    echo "Building gradle-pitest-plugin master snapshot ($GRADLE_PLUGIN_SNAPSHOT_VERSION)..."
    if [[ ! -d "$GRADLE_PLUGIN_CLONE_DIR/.git" ]]; then
        mkdir -p "$(dirname "$GRADLE_PLUGIN_CLONE_DIR")"
        git clone https://github.com/szpak/gradle-pitest-plugin.git "$GRADLE_PLUGIN_CLONE_DIR" \
            > "$RESULTS_DIR/setup-gradle-snapshot.log" 2>&1
    else
        (
            git -C "$GRADLE_PLUGIN_CLONE_DIR" fetch origin master
            git -C "$GRADLE_PLUGIN_CLONE_DIR" checkout master
            git -C "$GRADLE_PLUGIN_CLONE_DIR" reset --hard origin/master
        ) >> "$RESULTS_DIR/setup-gradle-snapshot.log" 2>&1
    fi
    (
        cd "$GRADLE_PLUGIN_CLONE_DIR" &&
            with_java "$JAVA17" ./gradlew --no-daemon publishToMavenLocal -x test -PskipSigning
    ) >> "$RESULTS_DIR/setup-gradle-snapshot.log" 2>&1
    if [[ $? -ne 0 || ! -f "$SNAPSHOT_JAR" ]]; then
        echo "Failed to build gradle-pitest-plugin snapshot; see $RESULTS_DIR/setup-gradle-snapshot.log" >&2
        exit 1
    fi
fi

PLAIN_POM="$ROOT/maven/plain-junit6/pom.xml"
PLAIN_REPORT="$ROOT/maven/plain-junit6/target/pit-reports/mutations.xml"
SPRING_POM="$ROOT/maven/spring-boot4/pom.xml"
SPRING_REPORT="$ROOT/maven/spring-boot4/target/pit-reports/mutations.xml"
GRADLE_FIXTURE="$ROOT/gradle/spring-boot4"
GRADLE_REPORT="$GRADLE_FIXTURE/build/reports/pitest/mutations.xml"
GRADLEW="$GRADLE_FIXTURE/gradlew"

for jdk in 17 25; do
    run_expect_pass "maven-plain-junit6-jdk${jdk}" "$jdk" "$PLAIN_REPORT" \
        "$MAVEN_BIN" -B -f "$PLAIN_POM" verify org.pitest:pitest-maven:mutationCoverage

    for spring_boot in 4.0.11 4.2.1; do
        run_expect_pass "maven-spring-boot-${spring_boot}-jdk${jdk}" "$jdk" "$SPRING_REPORT" \
            "$MAVEN_BIN" -B -f "$SPRING_POM" \
                -Dspring-boot.version="$spring_boot" \
                -Dpitest.junit5.plugin.version=1.2.3 \
                verify org.pitest:pitest-maven:mutationCoverage
    done

    run_expect_pass "maven-spring-boot-4.2.1-fork-plugin-jdk${jdk}" "$jdk" "$SPRING_REPORT" \
        "$MAVEN_BIN" -B -f "$SPRING_POM" \
            -Dspring-boot.version=4.2.1 \
            -Dpitest.junit5.plugin.version="$FORK_PLUGIN_VERSION" \
            verify org.pitest:pitest-maven:mutationCoverage
done

gradle_run() {
    local scenario="$1" jdk="$2" expectation="$3"
    shift 3
    local args=(
        "$GRADLEW" -p "$GRADLE_FIXTURE" --no-daemon clean test pitest
        "$@"
    )
    if [[ "$expectation" == "pass" ]]; then
        run_expect_pass "$scenario" "$jdk" "$GRADLE_REPORT" "${args[@]}"
    else
        run_expect_failure "$scenario" "$jdk" "Failed to load JUnit Platform" "${args[@]}"
    fi
}

for jdk in 17 25; do
    gradle_run "gradle-released-bom-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=false -PexplicitLauncher=true
    gradle_run "gradle-released-bom-auto-launcher-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=false -PexplicitLauncher=false
    gradle_run "gradle-released-dm-explicit-launcher-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=true -PexplicitLauncher=true
    gradle_run "gradle-released-dm-workaround-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=true -PexplicitLauncher=true \
        -PdisableLauncherAutoAdd=true
    gradle_run "gradle-released-dm-auto-launcher-jdk${jdk}" "$jdk" fail \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=true -PexplicitLauncher=false
    gradle_run "gradle-snapshot-dm-auto-launcher-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion="$GRADLE_PLUGIN_SNAPSHOT_VERSION" \
        -PuseDependencyManagement=true -PexplicitLauncher=false
    gradle_run "gradle-snapshot-bom-auto-launcher-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion="$GRADLE_PLUGIN_SNAPSHOT_VERSION" \
        -PuseDependencyManagement=false -PexplicitLauncher=false
    gradle_run "gradle-snapshot-dm-fork-plugin-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion="$GRADLE_PLUGIN_SNAPSHOT_VERSION" \
        -PuseDependencyManagement=true -PexplicitLauncher=false \
        -Pjunit5PluginVersion="$FORK_PLUGIN_VERSION"
    gradle_run "gradle-released-bom-fork-plugin-jdk${jdk}" "$jdk" pass \
        -PpitestGradlePluginVersion=1.19.0 -PuseDependencyManagement=false -PexplicitLauncher=true \
        -Pjunit5PluginVersion="$FORK_PLUGIN_VERSION"
done

gradle_run "gradle-sb4011-released-bom-jdk17" 17 pass \
    -PspringBootVersion=4.0.11 -PpitestGradlePluginVersion=1.19.0 \
    -PuseDependencyManagement=false -PexplicitLauncher=true
gradle_run "gradle-sb4011-released-dm-auto-jdk17" 17 fail \
    -PspringBootVersion=4.0.11 -PpitestGradlePluginVersion=1.19.0 \
    -PuseDependencyManagement=true -PexplicitLauncher=false
gradle_run "gradle-sb4011-snapshot-dm-auto-jdk17" 17 pass \
    -PspringBootVersion=4.0.11 -PpitestGradlePluginVersion="$GRADLE_PLUGIN_SNAPSHOT_VERSION" \
    -PuseDependencyManagement=true -PexplicitLauncher=false

echo
echo "Summary ($SUMMARY):"
column -t -s $'\t' "$SUMMARY" || cat "$SUMMARY"
echo
if [[ $FAILURES -ne 0 ]]; then
    echo "$FAILURES scenario(s) did not match expectations." >&2
    exit 1
fi
echo "All compatibility scenarios matched expectations."
