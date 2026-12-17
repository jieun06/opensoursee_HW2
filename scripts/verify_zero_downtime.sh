#!/usr/bin/env bash
set -u

BASE_URL="${BASE_URL:-http://localhost:8000}"
LOG_FILE="${VERIFY_LOG_FILE:-${RUNNER_TEMP:-/tmp}/voice-spectrum-verification.tsv}"
STATE_FILE="${VERIFY_STATE_FILE:-${RUNNER_TEMP:-/tmp}/voice-spectrum-phase}"
MODE="${1:-run}"

if [[ "$MODE" == "start" ]]; then
  pkill -f "verify_zero_downtime.sh _loop" 2>/dev/null || true
  : > "$LOG_FILE"
  echo "Before" > "$STATE_FILE"
  "$0" _loop >/dev/null 2>&1 &
  echo $! > "${STATE_FILE}.pid"

elif [[ "$MODE" == "_loop" ]]; then
  while true; do
    phase=$(cat "$STATE_FILE" 2>/dev/null || echo "Before")
    utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    kst=$(TZ=Asia/Seoul date +%Y-%m-%dT%H:%M:%S%z)
    code=$(curl -sS -m 5 -o /dev/null -w "%{http_code}" "$BASE_URL/" 2>/dev/null || echo "000")
    [[ "$code" == "200" ]] && ok="true" || ok="false"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$phase" "$utc" "$kst" "$code" "$ok" "static" >> "$LOG_FILE"
    sleep 1
  done

elif [[ "$MODE" == "phase" ]]; then
  echo "${2:?phase required}" > "$STATE_FILE"

elif [[ "$MODE" == "stop" ]]; then
  if [[ -f "${STATE_FILE}.pid" ]]; then
    kill "$(cat "${STATE_FILE}.pid")" 2>/dev/null || true
    rm -f "${STATE_FILE}.pid"
  fi
  pkill -f "verify_zero_downtime.sh _loop" 2>/dev/null || true

elif [[ "$MODE" == "report" ]]; then
  if [[ ! -f "$LOG_FILE" ]]; then
    printf '%s\n' "| Phase | Total | Success | Failed | Success Rate | Version |" "|---|---:|---:|---:|---:|---|"
    exit 0
  fi
  awk -F '\t' '
    BEGIN {
      print "| Phase | Total | Success | Failed | Success Rate | Version |"
      print "|---|---:|---:|---:|---:|---|"
    }
    {
      n[$1]++
      if ($4 == "200" && $5 == "true") ok[$1]++
      if (!ver[$1]) ver[$1] = $6
    }
    END {
      phases[1] = "Before"; phases[2] = "During"; phases[3] = "After"
      for (i = 1; i <= 3; i++) {
        p = phases[i]
        t = n[p] + 0
        s = ok[p] + 0
        f = t - s
        rate = (t > 0) ? (100 * s / t) : 0
        v = (ver[p] != "") ? ver[p] : "static"
        printf "| %s | %d | %d | %d | %.2f%% | %s |\n", p, t, s, f, rate, v
      }
    }
  ' "$LOG_FILE"
fi
