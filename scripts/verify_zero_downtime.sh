#!/usr/bin/env bash
set -u
BASE_URL="${BASE_URL:-http://localhost:8000}"
LOG_FILE="${VERIFY_LOG_FILE:-${RUNNER_TEMP:-/tmp}/voice-spectrum-verification.tsv}"
STATE_FILE="${VERIFY_STATE_FILE:-${RUNNER_TEMP:-/tmp}/voice-spectrum-phase}"
MODE="${1:-run}"
if [[ "$MODE" == "start" ]]; then
  : > "$LOG_FILE"; echo Before > "$STATE_FILE"
  ( while true; do
      phase=$(cat "$STATE_FILE" 2>/dev/null || echo Before); utc=$(date -u +%Y-%m-%dT%H:%M:%SZ); kst=$(TZ=Asia/Seoul date +%Y-%m-%dT%H:%M:%S%z)
      body=$(curl -sS -m 5 -D - "$BASE_URL/health" 2>/dev/null || true); code=$(printf '%s\n' "$body" | head -1 | awk '{print $2}')
      version=$(printf '%s\n' "$body" | awk 'BEGIN{IGNORECASE=1} /^X-App-Version:/ {sub(/^X-App-Version:[[:space:]]*/, ""); gsub(/\r/, ""); print; exit}')
      if [[ -z "$version" ]]; then
        version=$(printf '%s\n' "$body" | python3 -c 'import json,sys
try:
    print(json.load(sys.stdin).get("version", ""))
except Exception:
    print("")')
      fi
      [[ "$code" == 200 ]] && ok=true || ok=false
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$phase" "$utc" "$kst" "${code:-000}" "$ok" "${version:-unknown}" >> "$LOG_FILE"
      sleep 1
    done ) & echo $! > "${STATE_FILE}.pid"
elif [[ "$MODE" == "phase" ]]; then echo "${2:?phase required}" > "$STATE_FILE"
elif [[ "$MODE" == "stop" ]]; then kill "$(cat "${STATE_FILE}.pid")" 2>/dev/null || true
elif [[ "$MODE" == "report" ]]; then
  if [[ ! -f "$LOG_FILE" ]]; then
    printf '%s\n' "| Phase | Total | Success | Failed | Success Rate | Version |" "|---|---:|---:|---:|---:|---|"
    exit 0
  fi
  awk -F '\t' 'BEGIN{print "| 구간 | 총 요청 수 | 성공(200) | 실패 | 성공률(%) | 전환된 버전 |\n|---|---:|---:|---:|---:|---|"} {n[$1]++; if($4==200 && $5=="true") ok[$1]++; if(!version[$1]) version[$1]=$6} END{for(i=1;i<=3;i++){p=(i==1?"Before":i==2?"During":"After"); printf "| %s | %d | %d | %d | %.2f | %s |\n",p,n[p],ok[p],n[p]-ok[p],n[p]?100*ok[p]/n[p]:0,version[p]}}' "$LOG_FILE"
fi
