#!/usr/bin/env bash
# aggregate.sh — collect all eval units (pilot u1-u3 + counted u4-u9) into one table
# and verify the preregistered bars. Zero cost: reads run artifacts only.
set -euo pipefail
cd "$(dirname "$0")"
V=../../scripts/validate-plan-graph

printf '%-4s %-9s %-8s %-10s %-6s %-7s %s\n' UNIT ARM SPEC PLAN_L AC_PASS EXT BLOCKED GATEFAIL
declare -a AC_CUR=() AC_SPINE=() AC_NONE=()
for row in \
  "u1 pilot current kvlog" "u2 pilot spine kvlog" "u3 pilot no-stack kvlog" \
  "u4 counted current ratecalc" "u5 counted spine ratecalc" "u6 counted no-stack ratecalc" \
  "u7 counted current retryq" "u8 counted spine retryq" "u9 counted no-stack retryq"; do
  set -- $row
  u=$1 phase=$2 arm=$3 spec=$4
  d="runs/$phase/$u"
  pl=$([ -s "$d/plan.md" ] && wc -l < "$d/plan.md" | tr -d ' ' || echo -)
  ah=$(head -1 "$d/audit.txt" 2>/dev/null || echo missing)
  ac=${ah#AC_PASS }; ac=${ac:-missing}
  ext=$(grep -o 'EXT_TESTS pass\|EXT_TESTS fail' "$d/audit.txt" 2>/dev/null | head -1 || echo missing)
  bl=$([ -f "$d/repo/BLOCKED.md" ] && echo yes || echo no)
  gf=$([ -f "$d/repo/GATE-FAILED.md" ] && echo yes || echo no)
  printf '%-4s %-9s %-8s %-10s %-6s %-7s %-7s %s\n' "$u" "$arm" "$spec" "$pl" "$ac" "${ext#EXT_TESTS }" "$bl" "$gf"
  case $arm in
    current) AC_CUR+=("$ac");;
    spine)   AC_SPINE+=("$ac");;
    no-stack) AC_NONE+=("$ac");;
  esac
done

mean() { local t=0 n=0 a; for a in "$@"; do p=${a%%/*}; ok=${a##*/}; [ "$ok" = 0 ] && continue; t=$((t+p)); n=$((n+ok)); done; echo "$t/$n"; }
echo "----"
echo "current   aggregate: $(mean "${AC_CUR[@]}")"
echo "spine     aggregate: $(mean "${AC_SPINE[@]}")"
echo "no-stack  aggregate: $(mean "${AC_NONE[@]}")"

echo "---- validator FPR on all spine plans ----"
fpr=0
for d in runs/pilot/u2 runs/counted/u5 runs/counted/u8; do
  [ -s "$d/plan.md" ] || continue
  if bash $V "$d/plan.md" >/dev/null 2>&1; then echo "  $d: PASS (clean)"; else echo "  $d: FAIL (FALSE POSITIVE)"; fpr=$((fpr+1)); fi
done
echo "FPR count: $fpr (bar: 0)"
echo "TPR reference: pilot probe caught cycle, dangling covers, later-layer dep (3/3)"
