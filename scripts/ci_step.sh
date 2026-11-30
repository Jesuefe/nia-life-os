#!/usr/bin/env bash
# Runs a CI command; on failure, surfaces the last lines of output as a GitHub annotation.
name="$1"; shift
log="$(mktemp)"
set -o pipefail
"$@" 2>&1 | tee "$log"
code=${PIPESTATUS[0]}
if [ "$code" -ne 0 ]; then
  msg=$(grep -E "error|Error|ERROR|FAILURE|What went wrong|e: |Exception" "$log" | grep -v "^\s*at " | tail -25)
  [ -z "$msg" ] && msg=$(tail -30 "$log")
  msg="${msg//'%'/'%25'}"; msg="${msg//$'\r'/}"; msg="${msg//$'\n'/'%0A'}"
  echo "::error title=${name} failed::${msg}"
fi
exit "$code"
