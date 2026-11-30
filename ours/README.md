# Our MPQExtractor (branch `ours` of Ralle/MPQExtractor)

A fork of [Kanma/MPQExtractor](https://github.com/Kanma/MPQExtractor) kept so that every project that ships
MPQExtractor runs **one** binary that we can build and reason about. MPQExtractor is a thin wrapper around
[StormLib](https://github.com/ladislav-zezula/StormLib), so nearly every change we want is a StormLib change.
That is what this branch is: upstream MPQExtractor `master` + our MPQExtractor fixes that are still PRs, and a
`StormLib` submodule that points at our fork (`Ralle/StormLib`, branch `ours`) instead of upstream, until our
PRs are merged.

| Pin | Value |
|---|---|
| MPQExtractor | this branch, based on Kanma `master` (`git log upstream/master..ours`), plus our open PRs: [Kanma#29](https://github.com/Kanma/MPQExtractor/pull/29) `--max-size`/`--max-total` (branch `add-size-limits`), [Kanma#30](https://github.com/Kanma/MPQExtractor/pull/30) keep extracted files inside `--dest` (branch `reject-unsafe-names`) |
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
  files" list print names as they are, so a caller that computes where a file landed applies the same
  rule. (Until 2026-11-30 such names were skipped when searching and refused as exact names.)
  `verify.sh` checks this with `tests/unsafe-names.w3x` (built by `tools/unsafe-names/`).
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
