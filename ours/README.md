# Our MPQExtractor (branch `ours` of Ralle/MPQExtractor)

A fork of [Kanma/MPQExtractor](https://github.com/Kanma/MPQExtractor) kept so that every project that ships
MPQExtractor runs **one** binary that we can build and reason about. MPQExtractor is a thin wrapper around
[StormLib](https://github.com/ladislav-zezula/StormLib), so nearly every change we want is a StormLib change.
That is what this branch is: upstream MPQExtractor `master` + our MPQExtractor fixes that are still PRs, and a
`StormLib` submodule that points at our fork (`Ralle/StormLib`, branch `ours`) instead of upstream, until our
PRs are merged.

| Pin | Value |
|---|---|
| MPQExtractor | this branch, based on Kanma `master` (`git log upstream/master..ours`), plus our open PRs: [Kanma#29](https://github.com/Kanma/MPQExtractor/pull/29) `--max-size`/`--max-total` (branch `add-size-limits`), [Kanma#30](https://github.com/Kanma/MPQExtractor/pull/30) keep extracted files inside `--dest` (branch `reject-unsafe-names`), [Kanma#31](https://github.com/Kanma/MPQExtractor/pull/31) `--report` and no overwrites within a run (branch `report-extracted-paths`). Each PR branch is merged into `ours` (`git merge-base --is-ancestor origin/<branch> ours`) |
| StormLib | submodule commit; `.gitmodules` says url `Ralle/StormLib`, branch `ours`: `relax-sector-size-check` merged with `fast-search-protected-maps` |
| Why not upstream StormLib | [StormLib#455](https://github.com/ladislav-zezula/StormLib/pull/455): accept sector size shift 0 (fixes 15 of 93 old EpicWar maps written by optimizer tools); `fast-search-protected-maps`: searching archives padded with tens of thousands of fake entries in seconds instead of hours (not yet sent upstream) |

Everything of ours that is not a pin lives here in `ours/`, so the branch rebases cleanly on Kanma.

```
ours/scripts/build.sh     # build ours/dist/MPQExtractor from the current tree (container, Debian bookworm)
ours/scripts/verify.sh    # check it against ours/tests/samples and a baseline binary
```

**Using the binary in a project:** the fork doesn't know who uses it. A project that ships MPQExtractor copies
`ours/dist/MPQExtractor` in itself, checks its sha256 against `ours/dist/BUILD-INFO.txt`, and commits it there
with a note of the `BUILD-INFO` line it came from.

## Status of StormLib#455 (2026-10-04)

The maintainer replaced our PR with his own commit `744ec1d` ("Fixed opening MPQs with zero size shift"): the same
one-line change (plus a test), but on his work branch `LZ_EncryptedMapSupport_W3XD` (9 commits ahead of `master`,
adds support for encrypted w3xe maps), not on `master` yet. #455 is still open. We built MPQExtractor against that
branch to check: identical results to ours on 20 maps (the 15 shift-0 ones work, the 5 tampered ones still fail),
so tracking it gains nothing yet. **When it reaches `master`:** point `.gitmodules` at
`ladislav-zezula/StormLib` `master`, update the submodule, rebuild, verify, install, and send Kanma a
"Update StormLib submodule" PR like #26. Delete `Ralle/StormLib` branch `relax-sector-size-check` and the
`test-map-bns` release on the fork once nothing needs them.

## Workflow

- **New StormLib fix:** commit it in `StormLib/` on a branch of `Ralle/StormLib`, open the upstream PR from that
  branch, and merge that branch into StormLib `ours`. Then `build.sh` -> `verify.sh`, and commit
  `ours/dist/` here. Projects take the new binary themselves (above).
- **New MPQExtractor fix:** a branch off Kanma `master` with the fix, the upstream PR from that branch, and a
  merge of the branch into `ours`.
- **PR merged upstream:** point `.gitmodules` back at `ladislav-zezula/StormLib` `master` (once it contains the
  fix), update the submodule, delete our branch from the fork. The binary stays the same except for upstream's
  other changes.
- **Update from Kanma:** `git fetch upstream && git rebase upstream/master` (only `.gitmodules`, `StormLib` and
  `ours/` + `.dockerignore` should differ).
- `StormLib/` here has remotes `origin` (Ralle/StormLib) and `upstream` (ladislav-zezula/StormLib).

## Knowledge worth keeping

- StormLib's own test suite needs ~25 GB of MPQs that are only on Terabox (StormLib#394), which requires an
  app and shows undismissable ads, so we do not run it. For PRs we run ASan/UBSan over real maps plus
  header fuzzing (`ours/tools/stormlib-probe/`) and ask the maintainer to run his suite.
- UBSan reports a misaligned `ULONGLONG` load at `SFileAttributes.cpp:201` on ordinary archives (upstream bug).
  Strict `-fno-sanitize-recover` builds abort on it; use recoverable UBSan.
- 24 of the 93 oldest unparsed EpicWar maps still fail with #455: 5 have deliberately tampered encrypted or
  compressed files that StormLib rejects as corrupt; 4 extract fine but fail later in EpicWar's `parseW3I`.
- **Where files land:** an entry is written at a path made from its name that stays inside `--dest`
  (Kanma#30): the name is split on `\` and `/`; a drive prefix (a first component like `c:`), empty
  components, `.` and `..` are dropped; control characters become `_`. With `--fullpath` the rest is
  written as `<dest>/<a>/<b>/<c>` with folders created; without it, as `<dest>/<last component>`.
  `--lowercase` lowercases that output path. So `\x.blp` -> `x.blp`, `..\..\x.txt` -> `x.txt`,
  `c:\x.txt` -> `x.txt`, `war3map.\..\..\x.txt` -> `war3map./x.txt`. A name with nothing left (`..`,
  `\`) is skipped with `Skipping unsafe file name: <name>` on stderr (exit code still 0). Only the write
  path changes: the entry is looked up in the archive by its own name, and `--search` and the "Found
  files" list print names as they are; a caller that needs to know where a file landed reads
  `--report` (below) rather than re-applying this rule. (Until 2026-11-30 such names were skipped when searching and refused as exact names.)
  `verify.sh` checks this with `tests/unsafe-names.w3x` (built by `tools/unsafe-names/`).
- **Two entries, one output path** (Kanma#31): when an entry's output path (after sanitising, taking
  the last component without `--fullpath`, and `--lowercase`) was already written by an earlier entry
  of the same run, it is written next to it as `name (2).ext`, then `name (3).ext`, ... (the first
  free one; the extension is the last component from its last `.`, unless that `.` is its first
  character), with or without `--report`. Examples: `a\same.txt` and `b\same.txt` without
  `--fullpath`; `upper\Case.txt` and `lower\case.txt` with `--lowercase`; `dup.txt`, `\dup.txt` and
  `..\dup.txt` with `--fullpath`. Paths are compared exactly (case is folded only on Windows/macOS
  builds). Files in `--dest` from before the run are overwritten as before. Until 2026-12-01 the later
  entry silently overwrote the earlier one. None of the 16 samples has such a collision, so their
  output is byte-identical to the previous binary. `verify.sh` checks this with
  `tests/collisions.w3x` (built by `tools/collisions/`).
- **Plain names first** (Kanma#31, 2026-12-01): which entry gets a path is planned before anything
  is written. An entry whose name is unchanged by sanitising (its output path equals the name with
  `\` -> `/`: no leading, trailing or doubled separator, no `.`/`..`, no drive prefix, no control
  character) is extracted before the others, whatever the archive order; ties keep search order. So
  of `\war3map.w3i` (a decoy with other data, earlier in the hash table) and `war3map.w3i`, the
  real `war3map.w3i` is written at `war3map.w3i` and the decoy is `renamed` to `war3map (2).w3i`.
  Before, the first in hash-table order won.
- **One block, several entries: `duplicate`** (Kanma#31, 2026-12-01): several hash-table entries can
  point at one block (map protectors and some editors). Storm names a block once (the first name it
  learns, from the archive's `(listfile)` or `--applylist`) and its search returns every such entry
  under that name, so each was written as its own copy (`big.blp`, `big (2).blp`, ...,
  `big (21).blp`). Now, for a pattern extraction: each such entry is first given its own name, the
  first in the archive's `(listfile)` or the `--applylist` file (matching the pattern) that leads to
  that hash-table entry (`SFileEnumLocales` + `SFileOpenFileEx` + `SFileInfoHashIndex`), else it
  keeps the block's name; entries are grouped by block (`SFILE_FIND_DATA::dwBlockIndex`, the block
  table index, not the hash index); the group's first plain name (above), else its first writable
  name, is written; the others are reported `duplicate` with that file's path, and nothing more is
  written for them. A name with nothing left after sanitising is a `duplicate` too when its block was
  written under another name. An encrypted block counts as one only for names with the same last
  component (the key is made from it). `--max-total` counts the block once. Exact names (`-e name`)
  are one entry and unaffected. **Locales:** each locale of a name is its own hash-table entry,
  normally with its own block, so they are not duplicates; each is extracted by name as before
  (`extractFileAnyLocale`: the neutral locale first), i.e. unchanged. **Not covered:** two blocks
  holding the same bytes (seen on a real map: `...\BTNArcaneBlas2t.blp` and
  `...\\BTNArcaneBlas2t.blp`, blocks 4629 and 4627 at different offsets) are different blocks:
  the plain name is `written`, the other `renamed`; deduplicating content is the caller's job. None of
  the 16 samples has a shared block: their output is byte-identical to the previous binary.
  `verify.sh` checks both rules with `tests/collisions.w3x`.
- **`--report <file>`** (Kanma#31): during extraction (`-e`; `--report` without `-e` is an error,
  exit 255), one line per matched entry, in extraction order, written as it goes:

  ```
  <status>\t<entry name as in the archive>\t<path written, relative to --dest, '/' separators>\n
  ```

  | Status | Meaning | Path column |
  |---|---|---|
  | `written` | extracted at the path made from its name | that path |
  | `renamed` | that path was already written earlier in this run (by an entry with other data), so it went to a unique sibling | where it actually went, e.g. `icon (2).blp` |
  | `duplicate` | its data is a block already written in this run under another entry (above); not written again | that entry's path (so a path can appear on several lines) |
  | `skipped` | nothing of the name is left after sanitising (`..`, `\`); also `Skipping unsafe file name:` on stderr | empty |
  | `too-large` | over `--max-size`; or not extracted because `--max-total` was reached; or an exact name refused by either limit (then the line is written before exit 255) | empty |
  | `failed` | could not be extracted (not found, unreadable data) | the partial (often empty) file Storm left, if any, else empty; such a file is not written over by a later entry |

  Escaping: in both name and path, `\` is written as `\\`, tab as `\t`, CR as `\r`, newline as `\n`;
  every other byte is written as is (names are bytes from the archive, normally ASCII or UTF-8; the
  report is never transcoded). So the archive name `war3mapImported\x.blp` appears as
  `war3mapImported\\x.blp`; unescape with e.g. `printf %b` or by replacing `\\`, `\t`, `\r`, `\n`.
  Here paths are sanitised, so they never contain `\` or control characters; the path column is the
  file name on disk byte for byte. Every line has exactly three fields; every file the run left in
  `--dest` (when it starts empty) appears in exactly one line's path column, not counting `duplicate`
  lines. A `duplicate` line comes right after the line of the entry that was written; when that entry
  was not written (`failed`, `too-large` at `--max-total`), its duplicates get its status and an
  empty path. The exit code is unchanged (0 except for the
  exact-name refusal and argument/archive errors). Example:

  ```
  written	war3map.w3i	war3map.w3i
  written	war3mapImported\\icon.blp	icon.blp
  renamed	ReplaceableTextures\\icon.blp	icon (2).blp
  duplicate	war3mapImported\\\\icon.blp	icon.blp
  skipped	..\\..	
  too-large	big.bin	
  failed	File00000000.xxx	File00000000.xxx
  ```
  (columns separated by tabs). `verify.sh` checks the report on every sample and fixture (well-formed, every
  reported path exists inside `--dest`, nothing in `--dest` unreported) plus the hostile-name,
  collision and size-limit cases above.
- **Size limits and exact names:** `--max-size` drops oversized pattern matches from the results, and
  `--max-total` stops a pattern extraction once that many bytes are written. An exact name given to `-e` is
  checked too (its declared size, read with `SFileGetFileSize`): over either limit it is refused with
  `Refusing oversized file: <name> (<size> bytes, limit <n>)` on stderr and exit code 255, and nothing is
  written. An entry can declare gigabytes that compress to a few megabytes. Without a limit nothing changes.
  `verify.sh` checks this with `tests/oversized-entry.w3x` (built by `tools/oversized-entry/`).
- A StormLib bug made extraction non-deterministic (fixed in `c91595a`);
  `verify.sh` checks determinism on every build.
- Baseline for `verify.sh`: the previous binary (StormLib `c91595a`) at `ours/work/MPQExtractor.baseline-c91595a`.
- Samples: `ours/tests/samples/` (gitignored). The shift-0 EpicWar maps are listed in
  `ours/tests/epicwar-sample-ids.txt`; `ours/scripts/fetch-epicwar-samples.sh` re-downloads them read-only.
