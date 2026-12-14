#!/usr/bin/env python3
"""Runs every standalone check in tests/.

Each check documents its own compile and run command in a leading comment, like:

    //   xcrun swiftc A.swift tests/Check.swift -o /tmp/check && /tmp/check

The comment stays the single source of truth, so a moved source file breaks its own check.
No framework, no network, no app build. Exit status 1 when any check fails.
"""

import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

JDK_BIN = Path("/opt/homebrew/opt/openjdk/bin")


def check_env() -> dict[str, str]:
    """Headers call bare `java`/`javac`; give them the Homebrew JDK without editing each one."""
    env = dict(os.environ)
    if JDK_BIN.is_dir():
        env["PATH"] = f"{JDK_BIN}:{env.get('PATH', '')}"
    return env


COMMAND_STARTS = ("/", "./", "xcrun", "swiftc", "javac", "java ", "cd ", "sh ", "bash", "python3", "node ",
                  "ENGINE_JAR=", "WORK=", "FIXTURE=", "$")


def comment_text(line: str) -> str | None:
    """Command text of a `//`, `/* */` or `*` line. None when the line is not a comment."""
    stripped = line.strip()
    if stripped in {"*/", "/**", "/*"}:
        return ""
    body = None
    if stripped.startswith("//"):
        body = stripped.lstrip("/")
    elif stripped.startswith("/*"):
        body = stripped[2:].lstrip("*")
    elif stripped.startswith("*"):
        body = stripped.lstrip("*")
    if body is None:
        return None
    if body.strip().startswith("</"):
        return ""
    return body.strip().strip("`")


def command_for(path: Path) -> str | None:
    lines = path.read_text().splitlines()
    start = None
    for index, line in enumerate(lines[:40]):
        text = comment_text(line)
        if text is not None and re.search(r"\b(swiftc|javac)\b", text):
            start = index
            break
    if start is None:
        return None
    parts: list[str] = []
    continued = False
    # A header may stack two commands (build, then run). A line that starts a new
    # command, after the previous one did not end with a backslash, joins with `&&`.
    for line in lines[start:]:
        text = comment_text(line)
        if text is None:
            break
        text = text.rstrip()
        if not text:
            # A command may wrap with a trailing backslash; a plain blank comment ends it.
            if continued:
                continue
            break
        # The join supplies the space a trailing backslash would escape.
        if text.endswith("\\"):
            text = text[:-1].rstrip()
        if parts and not continued:
            # Only a line that starts a command (or continues with `&&`) joins the block;
            # prose ends it.
            if text.startswith(("&&", "||")):
                pass
            elif text.startswith(COMMAND_STARTS):
                parts.append("&&")
            else:
                break
        parts.append(text)
        continued = line.rstrip().endswith("\\")
    while parts and parts[-1] in {"&&", "||"}:
        parts.pop()
    command = " ".join(parts).strip()
    return command or None


def main() -> int:
    checks = sorted(ROOT.glob("tests/*.swift")) + sorted(ROOT.glob("tests/*.java"))
    if not checks:
        print("no checks in tests/")
        return 1
    failed: list[str] = []
    skipped: list[str] = []
    for path in checks:
        name = path.name
        command = command_for(path)
        if command is None:
            skipped.append(name)
            print(f"SKIP {name} (no command in its header)")
            continue
        result = subprocess.run(command, cwd=ROOT, shell=True, capture_output=True, text=True,
                            env=check_env())
        if result.returncode == 0:
            print(f"PASS {name}")
            continue
        failed.append(name)
        print(f"FAIL {name}")
        for stream in (result.stdout, result.stderr):
            for line in stream.strip().splitlines()[-12:]:
                print(f"     {line}")
    # Source audits that need no Swift build.
    for audit in ("check-settings-defaults.py",):
        script = ROOT / "scripts" / audit
        if not script.exists():
            continue
        result = subprocess.run([sys.executable, str(script)], cwd=ROOT,
                                capture_output=True, text=True)
        if result.returncode == 0:
            print(f"PASS scripts/{audit}")
        else:
            failed.append(f"scripts/{audit}")
            print(f"FAIL scripts/{audit}")
            for line in (result.stdout + result.stderr).strip().splitlines()[-12:]:
                print(f"     {line}")

    # The storage check is a shell script, and the engine checks run from scripts/compat-*.
    storage = ROOT / "scripts" / "check-storage.sh"
    if storage.exists():
        result = subprocess.run(["sh", str(storage)], cwd=ROOT, capture_output=True, text=True)
        if result.returncode == 0:
            print("PASS scripts/check-storage.sh")
        else:
            failed.append("scripts/check-storage.sh")
            print("FAIL scripts/check-storage.sh")
            for line in (result.stdout + result.stderr).strip().splitlines()[-12:]:
                print(f"     {line}")

    print(f"\n{len(checks) - len(failed) - len(skipped)} passed, {len(failed)} failed, "
          f"{len(skipped)} skipped")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
