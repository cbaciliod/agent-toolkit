#!/usr/bin/env bash
# Phase 0 toolchain: finds a matching JDK, detects Maven/Gradle and runs compile, tests and linters.
# Usage: toolchain.sh <project-dir> <log-dir>
# Prints one line per step: OK | FALLA | NO VERIFICADO, with the log that proves it.
# Exit: 0 all OK · 1 something failed · 2 could not be verified (no JDK / tool / dependencies)
set -u
proj=${1:?project dir}; logs=${2:?log dir}
mkdir -p "$logs" && logs=$(cd "$logs" && pwd)
cd "$proj" || exit 2
worst=0

report() { printf '%-14s | %-22s | %s\n' "$1" "$2" "$3"; }
unverified() { report "NO VERIFICADO" "$1" "$2"; [ "$worst" -eq 1 ] || worst=2; }

# --- Build tool. CI prefers the one the repo declares; pom.xml wins when both exist ---
if [ -f pom.xml ]; then tool=maven
elif [ -f build.gradle ] || [ -f build.gradle.kts ]; then tool=gradle
else unverified "build" "no hay pom.xml ni build.gradle"; exit 2; fi

# --- Java version required by the project ---
if [ "$tool" = maven ]; then
  want=$(grep -oE '<(java.version|maven.compiler.release|maven.compiler.source|release)>[0-9.]+' pom.xml | head -1 | sed 's/.*>//')
else
  want=$(cat build.gradle* | grep -oE '(sourceCompatibility|JavaLanguageVersion\.of|VERSION_)[^0-9]*[0-9][0-9._]*' | head -1 | grep -oE '[0-9][0-9._]*$' | tr _ .)
fi
want=${want#1.}; want=${want:-desconocida}

# --- A JDK (javac, not just a JRE) of that major version ---
major() { "$1/bin/javac" -version 2>&1 | grep -oE '[0-9]+(\.[0-9]+)?' | head -1 | sed 's/^1\.//; s/\..*//'; }
jdk=
for d in "${JAVA_HOME:-}" "$HOME"/.jdks/* "$HOME"/.sdkman/candidates/java/* /usr/lib/jvm/* \
         /Library/Java/JavaVirtualMachines/*/Contents/Home \
         "/c/Program Files/Eclipse Adoptium"/* "/c/Program Files/Java"/* "/c/Program Files/Amazon Corretto"/*; do
  d=${d//\\//}; d=${d%/}
  [ -n "$d" ] && { [ -x "$d/bin/javac" ] || [ -x "$d/bin/javac.exe" ]; } || continue
  if [ "$want" = desconocida ] || [ "$(major "$d")" = "$want" ]; then jdk=$d; break; fi
done
if [ -z "$jdk" ]; then unverified "JDK $want" "no hay un JDK $want instalado (un JRE no compila); usar el CI del PR"; exit 2; fi
export JAVA_HOME=$jdk PATH="$jdk/bin:$PATH"
report OK "JDK $want" "$jdk"

# --- Executable ---
if [ "$tool" = maven ]; then
  if command -v mvn >/dev/null 2>&1; then run=(mvn -B -ntp)
  elif [ -f mvnw ]; then run=(bash ./mvnw -B -ntp)
  else unverified "maven" "no hay mvn ni mvnw; usar el CI del PR"; exit 2; fi
  compile=(clean test-compile -Dcheckstyle.skip); tests=(test -Dcheckstyle.skip)
else
  if [ -f gradlew ]; then run=(bash ./gradlew --console=plain)
  elif command -v gradle >/dev/null 2>&1; then run=(gradle --console=plain)
  else unverified "gradle" "no hay gradlew ni gradle; usar el CI del PR"; exit 2; fi
  compile=(clean testClasses); tests=(test)
fi

# An unresolved private dependency or no network says nothing about the PR's code
env_error='Could not (resolve|find artifact|transfer)|status code: 40[13]|401 Unauthorized|403 Forbidden|UnknownHost|Connection (refused|timed out)|Non-resolvable parent|PKIX path|wget: |curl: |ClassNotFoundException: org\.apache\.maven\.wrapper|Could not find or load main class org\.apache\.maven'

step() { # name log args...
  local name=$1 log="$logs/$2.log"; shift 2
  if "${run[@]}" "$@" >"$log" 2>&1; then report OK "$name" "$log"; return 0; fi
  if grep -qE "$env_error" "$log"; then
    unverified "$name" "entorno, no código: $(grep -m1 -E "$env_error" "$log" | cut -c1-160) -> $log"
    # Names only, never values: which credentials settings.xml expects and nobody exported
    local v; for v in $(grep -oE '\$\{env\.[A-Za-z_]+' "$HOME/.m2/settings.xml" 2>/dev/null | sed 's/.*\.//' | sort -u); do
      [ -n "${!v:-}" ] || echo "                 falta la variable $v que usa ~/.m2/settings.xml"
    done
    return 2
  fi
  report FALLA "$name" "$(grep -m1 -E '^\[ERROR\]|error:|FAILED' "$log" | cut -c1-160) -> $log"; worst=1; return 1
}

step compile compile "${compile[@]}" || exit "$worst"
step tests tests "${tests[@]}"
if [ "$tool" = maven ]; then
  grep -q maven-checkstyle-plugin pom.xml && step checkstyle checkstyle checkstyle:check
  grep -q spotbugs-maven-plugin pom.xml && step spotbugs spotbugs spotbugs:check
else
  grep -qE 'checkstyle' build.gradle* && step checkstyle checkstyle checkstyleMain
  grep -qE 'spotbugs' build.gradle* && step spotbugs spotbugs spotbugsMain
fi

cov=$(find . -name 'jacoco*.xml' -path '*jacoco*' -not -path './config/*' 2>/dev/null | head -1)
[ -n "$cov" ] && report OK "reporte jacoco" "$proj/${cov#./}" || unverified "reporte jacoco" "no se generó jacoco.xml"
exit "$worst"
