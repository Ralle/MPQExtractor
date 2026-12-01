#!/usr/bin/env bash
# Verify dist/MPQExtractor against tests/samples/*.w3[xm] in a clean bookworm container.
# Usage: scripts/verify.sh [baseline-binary]   (baseline default: work/MPQExtractor.baseline-c91595a)
#  - every sample must yield a war3map.w3i
#  - output on every sample must match the baseline's wherever the baseline works
#  - two extraction runs must be byte-identical (determinism)
#  - entry names that would escape --dest are written inside it at a sanitised path, or skipped
#    when nothing of the name is left; never outside it (tests/unsafe-names.w3x)
#  - --max-size / --max-total refuse an oversized exact name (tests/oversized-entry.w3x)
#  - --report: well-formed, every reported path exists inside --dest and nothing else is there (all
#    samples and fixtures); sanitised paths and 'skipped' for hostile names; 'too-large' under the
#    limits; entries sharing an output path are all kept, a plain name at the path and the others
#    'renamed' with their own content, with or without --report; entries sharing one block written
#    once, under the plain name, the others 'duplicate' (tests/collisions.w3x)
set -euo pipefail
cd "$(dirname "$0")/.."   # = ours/
BASE="${1:-work/MPQExtractor.baseline-c91595a}"
cp "$BASE" /tmp/.mpqx-baseline.$$ 2>/dev/null || true
docker run --rm -v "$PWD:/w:ro" -v "/tmp/.mpqx-baseline.$$:/baseline:ro" debian:bookworm-slim bash -c '
new=/w/dist/MPQExtractor; fail=0; regress=0; fixed=0; T=$(printf "\t")
# check_report <dest> <report> <label>: three tab-separated fields per line and a known status;
# written/renamed/duplicate lines name a file inside <dest>, skipped/too-large an empty path,
# failed either (a partial file left behind, or none); no path twice except on duplicate lines,
# whose path is one a written/renamed line wrote; and every file in <dest> is in the report.
# Fields are unescaped with printf %b (ours/README.md).
check_report() {
  local d=$1 r=$2 l=$3 e=0 p q real
  [ -s "$r" ] || { echo "$l: report missing or empty"; return 1; }
  if awk -F"$T" "NF != 3 || \$1 !~ /^(written|renamed|duplicate|skipped|too-large|failed)\$/ || ((\$1 == \"written\" || \$1 == \"renamed\" || \$1 == \"duplicate\") && \$3 == \"\") || ((\$1 == \"skipped\" || \$1 == \"too-large\") && \$3 != \"\")" "$r" | grep -q .; then
    echo "$l: malformed report lines"; e=1; fi
  [ -z "$(grep -v "^duplicate$T" "$r" | cut -f3 | grep -v "^\$" | sort | uniq -d)" ] || { echo "$l: a path reported twice"; e=1; }
  [ -z "$(comm -23 <(grep "^duplicate$T" "$r" | cut -f3 | sort -u) <(grep -E "^(written|renamed)$T" "$r" | cut -f3 | sort -u))" ] \
    || { echo "$l: a duplicate of a path nothing wrote"; e=1; }
  while IFS= read -r p; do
    q=$(printf "%b" "$p"); real=$(realpath -m "$d/$q")
    case "$real" in "$(realpath "$d")"/*) ;; *) echo "$l: reported path outside --dest: $p"; e=1; continue;; esac
    [ -f "$real" ] || { echo "$l: reported path missing: $p"; e=1; }
  done < <(grep -v "^duplicate$T" "$r" | cut -f3 | grep -v "^\$")
  p=$(grep -v "^duplicate$T" "$r" | cut -f3 | grep -vc "^\$"); q=$(find "$d" -type f | wc -l)
  [ "$p" -eq "$q" ] || { echo "$l: $p file(s) reported with a path, $q in --dest"; e=1; }
  return $e
}
for f in /w/tests/samples/*.w3?; do
  rm -rf /t; mkdir -p /t/n /t/b
  $new -e war3map.w3i -o /t/n "$f" >/dev/null 2>&1; n=$(stat -c %s /t/n/war3map.w3i 2>/dev/null || echo 0)
  /baseline -e war3map.w3i -o /t/b "$f" >/dev/null 2>&1; b=$(stat -c %s /t/b/war3map.w3i 2>/dev/null || echo 0)
  [ "$n" -gt 100 ] || { echo "FAIL (new): $(basename $f)"; fail=$((fail+1)); }
  [ "$b" -gt 100 ] && [ "$n" != "$b" ] && { echo "REGRESSION (differs from baseline): $(basename $f)"; regress=$((regress+1)); }
  [ "$b" -le 100 ] && [ "$n" -gt 100 ] && fixed=$((fixed+1))
done
echo "samples: $(ls /w/tests/samples/*.w3? | wc -l)   extract failures: $fail   regressions vs baseline: $regress   fixed vs baseline: $fixed"
n=0; nf=0; for f in /w/tests/samples/*.w3? /w/tests/unsafe-names.w3x /w/tests/oversized-entry.w3x /w/tests/collisions.w3x; do
  for o in "--fullpath --lowercase" ""; do
    rm -rf /r; mkdir /r; $new --extract "*" $o --dest /r --report /r.tsv "$f" >/dev/null 2>&1
    check_report /r /r.tsv "report ($(basename $f) $o)" || fail=$((fail+1)); n=$((n+1))
    nf=$((nf + $(grep -c "^failed$T." /r.tsv)))
  done
done
echo "report: $n extractions checked (paths exist, inside --dest, nothing unreported; $nf failed entries left a partial file)"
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
# The report names each hostile entry as in the archive (backslashes doubled) with its sanitised
# path, and the names with nothing left as skipped.
rm -rf /x; mkdir -p /x/a/b/out
$new --extract "*" --lowercase --fullpath --dest /x/a/b/out --report /x.tsv /w/tests/unsafe-names.w3x >/dev/null 2>&1
for l in "written|ok\\\\nested\\\\fine.txt|ok/nested/fine.txt" "written|war3map.\\\\..\\\\..\\\\..\\\\escape1.txt|war3map./escape1.txt" \
         "written|..\\\\escape2.txt|escape2.txt" "written|c:\\\\drive-escape.txt|drive-escape.txt" \
         "written|ctl$(printf "\001")name.txt|ctl_name.txt" "skipped|..\\\\..|" "skipped|\\\\|"; do
  grep -qxF "$(printf "%s" "$l" | tr "|" "\t")" /x.tsv || { echo "report (unsafe names): no line: $l"; fail=$((fail+1)); }
done
echo "report: hostile names reported at their sanitised paths, nothing-left names as skipped"
# Entries that share an output path are all kept: the first is "written", later ones "renamed" to
# "name (2).ext", ... and every file holds the content of its own entry. tests/collisions.w3x has
# a\same.txt + b\same.txt + c\same (2).txt (plain names), upper\Case.txt + lower\case.txt (with
# --lowercase) and dup.txt + \dup.txt + ..\dup.txt (sanitised, with --fullpath).
c=/w/tests/collisions.w3x
for t in "|written same.txt,renamed same (2).txt,renamed same (2) (2).txt|a\\same.txt,b\\same.txt,c\\same (2).txt" \
         "--lowercase|written case.txt,renamed case (2).txt|upper\\Case.txt,lower\\case.txt" \
         "--fullpath|written dup.txt,renamed dup (2).txt,renamed dup (3).txt|dup.txt,\\dup.txt,..\\dup.txt"; do
  o=${t%%|*}; rest=${t#*|}; want=${rest%%|*}; names=${rest#*|}
  rm -rf /c /c2; mkdir /c /c2
  $new --extract "*" $o --dest /c --report /c.tsv "$c" >/dev/null 2>&1
  $new --extract "*" $o --dest /c2 "$c" >/dev/null 2>&1
  diff -r /c /c2 >/dev/null || { echo "collisions ($o): output differs without --report"; fail=$((fail+1)); }
  IFS=, read -ra W <<< "$want"; for w in "${W[@]}"; do
    cut -f1,3 /c.tsv | grep -qxF "${w%% *}$T${w#* }" || { echo "collisions ($o): no $w"; fail=$((fail+1)); }
  done
  IFS=, read -ra N <<< "$names"; for m in "${N[@]}"; do
    grep -rqxF "content of $m" /c || { echo "collisions ($o): content of $m lost"; fail=$((fail+1)); }
  done
  while IFS="$T" read -r st name p; do
    [ "$name" = "(listfile)" ] && continue
    [ "$(cat "/c/$(printf "%b" "$p")")" = "content of $(printf "%b" "$name")" ] || { echo "collisions ($o): $p does not hold $name"; fail=$((fail+1)); }
  done < <(grep -E "^(written|renamed)$T" /c.tsv)
done
echo "collisions: entries sharing an output path all kept, later ones renamed, each with its own content"
# A plain name gets its path whatever the hash-table order: the decoy "\war3map.w3i" (other
# data, earlier in the table) is renamed. Entries that share one block are written once, under
# the plain name ("dup\x.txt", last in the table; Storm calls the block "\dup\x.txt"), the
# others reported "duplicate" with its path; 21 entries of one block give one file.
for o in "--fullpath" "--fullpath --lowercase" ""; do
  case "$o" in --fullpath*) dx=dup/x.txt; big=alias/big.blp;; *) dx=x.txt; big=big.blp;; esac
  rm -rf /c; mkdir /c; $new --extract "*" $o --dest /c --report /c.tsv "$c" >/dev/null 2>&1
  for l in "written|war3map.w3i|war3map.w3i" "renamed|\\\\war3map.w3i|war3map (2).w3i" \
           "written|dup\\\\x.txt|$dx" "duplicate|\\\\dup\\\\x.txt|$dx" "duplicate|dup\\\\\\\\x.txt|$dx"; do
    grep -qxF "$(printf "%s" "$l" | tr "|" "\t")" /c.tsv || { echo "plain names ($o): no line: $l"; fail=$((fail+1)); }
  done
  [ "$(cat /c/war3map.w3i)" = "content of war3map.w3i" ] || { echo "plain names ($o): war3map.w3i does not hold the plain entry"; fail=$((fail+1)); }
  [ "$(cat "/c/$dx")" = "content of dup\\x.txt" ] && [ "$(find /c -name "x*.txt" | wc -l)" -eq 1 ] \
    || { echo "duplicates ($o): dup\\x.txt not written exactly once"; fail=$((fail+1)); }
  w=$(grep -cxF "written${T}alias\\\\big.blp$T$big" /c.tsv); u=$(grep -cxF "duplicate${T}alias\\\\big.blp$T$big" /c.tsv)
  [ "$w" -eq 1 ] && [ "$u" -eq 20 ] && [ "$(find /c -name "big*" | wc -l)" -eq 1 ] \
    || { echo "duplicates ($o): 21 entries of one block: $w written, $u duplicate, $(find /c -name "big*" | wc -l) file(s)"; fail=$((fail+1)); }
done
echo "plain names: written at their path whatever the order; one block written once, the other names duplicate"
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
# The report lists files left out by the limits as too-large, with no path.
rm -rf /o; mkdir /o; $new -e "*" --max-size 1M -o /o --report /o.tsv "$o" >/dev/null 2>&1
grep -qxF "too-large${T}big.bin$T" /o.tsv && [ ! -e /o/big.bin ] && grep -q "^written${T}war3map.w3i$T" /o.tsv || { echo "report: big.bin not too-large under --max-size"; fail=$((fail+1)); }
rm -rf /o; mkdir /o; $new -e big.bin --max-size 1M -o /o --report /o.tsv "$o" >/dev/null 2>&1
grep -qxF "too-large${T}big.bin$T" /o.tsv || { echo "report: refused exact name not too-large"; fail=$((fail+1)); }
rm -rf /o; mkdir /o; $new -e "*" --max-total 1K -o /o --report /o.tsv "$o" >/dev/null 2>&1
check_report /o /o.tsv "report (--max-total)" && [ "$(grep -c "^too-large$T" /o.tsv)" -ge 1 ] || { echo "report: nothing too-large after --max-total"; fail=$((fail+1)); }
echo "report: too-large under --max-size, for a refused exact name, and after --max-total"
exit $((fail + regress))'
rc=$?; rm -f /tmp/.mpqx-baseline.$$; exit $rc
