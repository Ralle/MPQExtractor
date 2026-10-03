# CLAUDE.md

This is Ralle's fork of Kanma/MPQExtractor, branch `ours`: our shared MPQExtractor build. Read `ours/README.md`.

- Build only with `ours/scripts/build.sh` (never hand-copy binaries). After a rebuild run `ours/scripts/verify.sh`
  (0 failures, 0 regressions) and commit `ours/dist/MPQExtractor` + `BUILD-INFO.txt`.
- `ours/scripts/install.sh` only copies the file into `ours/consumers.txt` projects. Committing it there is the
  user's call.
- Upstream first: fixes go to StormLib / Kanma as PRs (we have had Kanma #24, #26, #27 accepted).
- Do not push anything or open PRs without being asked. Never run the 25 GB Terabox test set locally.
