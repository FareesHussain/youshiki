#!/usr/bin/env bash
set -euo pipefail

JAR="${1:-$(cd "$(dirname "$0")/.." && pwd)/engine/compat/build/YoushikiEngine.jar}"
FORBIDDEN="${FORBIDDEN:-java/sql/ javax/sql/ java/awt/ java/beans/ javax/swing/ javax/accessibility/ javax/imageio/ javax/print/ javax/sound/ java/applet/ java/net/http/ java/rmi/ javax/script/ jdk/jdi/ jdk/crypto/cryptoki/ javax/transaction/xa/}"

if [ ! -f "$JAR" ]; then
  echo "[gate] missing jar: $JAR" >&2
  exit 2
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
unzip -p "$JAR" '*.class' > "$TMP"
CLASSES="$(unzip -Z1 "$JAR" '*.class' | wc -l | tr -d ' ')"
echo "[gate] jar=$JAR classes=$CLASSES"

failed=0
for token in $FORBIDDEN; do
  matches="$(grep -aEo "$token[A-Za-z0-9_\$]+" "$TMP" | sort -u || true)"
  if [ -n "$matches" ]; then
    echo "[gate] REJECT $token"
    echo "$matches" | while IFS= read -r match; do
      echo "[gate]   $match"
    done
    failed=1
  fi
done

if [ "$failed" -ne 0 ]; then
  echo "[gate] engine jar references modules outside the iOS runtime" >&2
  exit 1
fi
echo "[gate] PASS: no forbidden runtime module references"
