# Our MPQExtractor (branch `ours` of Ralle/MPQExtractor)

A fork of [Kanma/MPQExtractor](https://github.com/Kanma/MPQExtractor) kept so that EpicWar2, the client and
hivebeta2 share **one** binary that we can build and reason about. MPQExtractor is a thin wrapper around
[StormLib](https://github.com/ladislav-zezula/StormLib), so nearly every change we want is a StormLib change.
That is what this branch is: upstream MPQExtractor `master` + a `StormLib` submodule that points at our fork
(`Ralle/StormLib`, branch `relax-sector-size-check`) instead of upstream, until our PRs are merged.

| Pin | Value |
|---|---|
| MPQExtractor | this branch, based on Kanma `master` (`git log upstream/master..ours`) |
| StormLib | submodule commit; `.gitmodules` says url `Ralle/StormLib`, branch `relax-sector-size-check` |
| Why not upstream StormLib | [StormLib#455](https://github.com/ladislav-zezula/StormLib/pull/455): accept sector size shift 0 (fixes 15 of 93 old EpicWar maps written by optimizer tools) |

Everything of ours that is not a pin lives here in `ours/`, so the branch rebases cleanly on Kanma.

```
ours/scripts/build.sh     # build ours/dist/MPQExtractor from the current tree (container, Debian bookworm)
ours/scripts/verify.sh    # check it against ours/tests/samples and a baseline binary
ours/scripts/install.sh   # copy it into every project in ours/consumers.txt (no commits there)
```

## Workflow

- **New StormLib fix:** commit it in `StormLib/` on a branch of `Ralle/StormLib`, open the upstream PR from that
  branch, and make the submodule track it (or merge the branch into `relax-sector-size-check`). Then
  `build.sh` -> `verify.sh` -> `install.sh`, and commit the binary in each consumer yourself.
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
- the client documented a StormLib bug that made extraction non-deterministic (fixed in `c91595a`);
  `verify.sh` checks determinism on every build.
- Baseline for `verify.sh`: the previous binary (StormLib `c91595a`) at `ours/work/MPQExtractor.baseline-c91595a`.
- Samples: `ours/tests/samples/` (gitignored). The shift-0 EpicWar maps are listed in
  `ours/tests/epicwar-sample-ids.txt`; `ours/scripts/fetch-epicwar-samples.sh` re-downloads them read-only.
