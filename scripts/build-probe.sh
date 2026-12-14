#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk}
JAVAC="$JAVA_HOME/bin/javac"
JAR="$JAVA_HOME/bin/jar"
JAVA="$JAVA_HOME/bin/java"

mkdir -p "$ROOT/Java" "$ROOT/build/probe/engine" "$ROOT/build/probe/payload"

"$JAVAC" --release 17 -d "$ROOT/build/probe/engine" "$ROOT/engine/probe/RuntimeProbe.java"
"$JAVAC" --release 17 -d "$ROOT/build/probe/payload" "$ROOT/engine/probe/Payload.java"

"$JAR" --create --file "$ROOT/Java/ProbeEngine.jar" -C "$ROOT/build/probe/engine" .
"$JAR" --create --file "$ROOT/Java/ProbePayload.jar" -C "$ROOT/build/probe/payload" .

echo "Built:"
"$JAR" --list --file "$ROOT/Java/ProbeEngine.jar"
"$JAR" --list --file "$ROOT/Java/ProbePayload.jar"

"$JAVA" -cp "$ROOT/Java/ProbeEngine.jar" app.youshiki.RuntimeProbe "$ROOT/build/probe" "$ROOT/Java/ProbePayload.jar"
