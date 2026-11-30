#!/usr/bin/env bash
# Verify dist/MPQExtractor against tests/samples/*.w3[xm] in a clean bookworm container.
# Usage: scripts/verify.sh [baseline-binary]   (baseline default: work/MPQExtractor.baseline-c91595a)
#  - every sample must yield a war3map.w3i
#  - output on every sample must match the baseline's wherever the baseline works
#  - two extraction runs must be byte-identical (determinism)
#  - entry names that would escape --dest are written inside it at a sanitised path, or skipped
#    when nothing of the name is left; never outside it (tests/unsafe-names.w3x)
#  - --max-size / --max-total refuse an oversized exact name (tests/oversized-entry.w3x)
set -euo pipefail
cd "$(dirname "$0")/.."   # = ours/
BASE="${1:-work/MPQExtractor.baseline-c91595a}"
cp "$BASE" /tmp/.mpqx-baseline.$$ 2>/dev/null || true
docker run --rm -v "$PWD:/w:ro" -v "/tmp/.mpqx-baseline.$$:/baseline:ro" debian:bookworm-slim bash -c '
new=/w/dist/MPQExtractor; fail=0; regress=0; fixed=0
for f in /w/tests/samples/*.w3?; do
  rm -rf /t; mkdir -p /t/n /t/b
  $new -e war3map.w3i -o /t/n "$f" >/dev/null 2>&1; n=$(stat -c %s /t/n/war3map.w3i 2>/dev/null || echo 0)
  /baseline -e war3map.w3i -o /t/b "$f" >/dev/null 2>&1; b=$(stat -c %s /t/b/war3map.w3i 2>/dev/null || echo 0)
  [ "$n" -gt 100 ] || { echo "FAIL (new): $(basename $f)"; fail=$((fail+1)); }
  [ "$b" -gt 100 ] && [ "$n" != "$b" ] && { echo "REGRESSION (differs from baseline): $(basename $f)"; regress=$((regress+1)); }
  [ "$b" -le 100 ] && [ "$n" -gt 100 ] && fixed=$((fixed+1))
done
echo "samples: $(ls /w/tests/samples/*.w3? | wc -l)   extract failures: $fail   regressions vs baseline: $regress   fixed vs baseline: $fixed"
f=$(ls /w/tests/samples/fixture-*.w3x | head -1)
for r in 1 2; do rm -rf /d$r; $new --extract "*" --lowercase --fullpath --dest /d$r "$f" >/dev/null 2>&1; done
diff -rq /d1 /d2 >/dev/null && echo "determinism: two runs identical ($(find /d1 -type f | wc -l) files)" || { echo "determinism: DIFFERS"; fail=$((fail+1)); }
# Entry names that would escape --dest are written inside it: separators, a drive prefix, "."
# and ".." dropped, control characters as "_". Names with nothing left ("..\\..", "\\") are
# skipped with a note on stderr, and the run still succeeds.
mkdir -p /x/a/b/out
if ! $new --extract "*" --lowercase --fullpath --dest /x/a/b/out /w/tests/unsafe-names.w3x >/dev/null 2>/x.err; then
  echo "unsafe names: extraction failed"; fail=$((fail+1)); fi
out=$(cd /x && find a -type f | grep -v "^a/b/out/" | wc -l)
[ "$out" -eq 0 ] && echo "unsafe names: none written outside --dest" || { echo "unsafe names: $out file(s) written outside --dest"; fail=$((fail+1)); }
for p in ok/nested/fine.txt war3map./escape1.txt escape2.txt drive-escape.txt ctl_name.txt; do
  [ -f "/x/a/b/out/$p" ] || { echo "unsafe names: $p not extracted inside --dest"; fail=$((fail+1)); }
done
for n in "..\\.." "\\"; do
  grep -qxF "Skipping unsafe file name: $n" /x.err || { echo "unsafe names: $n not skipped"; fail=$((fail+1)); }
done
for n in "..\\escape2.txt|escape2.txt" "c:\\drive-escape.txt|drive-escape.txt"; do
  rm -rf /y; mkdir -p /y/a/out
  $new -e "${n%%|*}" -o /y/a/out /w/tests/unsafe-names.w3x >/dev/null 2>&1 && [ -f "/y/a/out/${n##*|}" ] && [ "$(find /y -type f | wc -l)" -eq 1 ] \
    || { echo "unsafe exact name not extracted inside --dest: ${n%%|*}"; fail=$((fail+1)); }
done
rm -rf /y; mkdir /y; $new -e "..\\.." -o /y /w/tests/unsafe-names.w3x >/dev/null 2>&1 && [ -z "$(ls -A /y)" ] || { echo "exact name with nothing left: not skipped"; fail=$((fail+1)); }
# An exact name larger than --max-size or --max-total is refused, and nothing is written.
o=/w/tests/oversized-entry.w3x
for lim in "--max-size 1M" "--max-total 1M"; do
  rm -rf /o; mkdir /o
  if $new -e big.bin $lim -o /o "$o" >/dev/null 2>/o.err; then echo "oversized exact name not refused ($lim)"; fail=$((fail+1));
  elif ! grep -q "^Refusing oversized file: big.bin (25165824 bytes, limit 1048576)" /o.err; then echo "oversized exact name: unexpected stderr ($lim): $(cat /o.err)"; fail=$((fail+1));
  elif [ -n "$(ls -A /o)" ]; then echo "oversized exact name: file written ($lim)"; fail=$((fail+1)); fi
done
rm -rf /o; mkdir /o; $new -e war3map.w3i --max-size 1M -o /o "$o" >/dev/null 2>&1 && [ -s /o/war3map.w3i ] || { echo "small exact name under --max-size not extracted"; fail=$((fail+1)); }
rm -rf /o; mkdir /o; $new -e big.bin -o /o "$o" >/dev/null 2>&1; s=$(stat -c %s /o/big.bin 2>/dev/null || echo 0)
[ "$s" -eq 25165824 ] && echo "oversized entry: refused under --max-size/--max-total, extracted without ($s bytes)" || { echo "oversized entry: $s bytes extracted without a limit"; fail=$((fail+1)); }
exit $((fail + regress))'
rc=$?; rm -f /tmp/.mpqx-baseline.$$; exit $rc
