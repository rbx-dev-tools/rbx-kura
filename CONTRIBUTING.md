# Contributing

The checks a change has to pass are in [`docs/bench.md`](docs/bench.md), and the rules of the code
in [`AGENTS.md`](AGENTS.md).

## Releasing

One version for the core and every module. `src/pesde.toml` is where it is read from.

1. `lune run release -- 0.1.1` sets the version in the 14 `pesde.toml`, the lock files and the
   README, turns the unreleased section of `CHANGELOG.md` into `0.1.1 (date)` with an empty one
   above, and prints the git commands.
2. Check the diff, then run those commands: commit, tag `v0.1.1`, push.

No page of the documentation is edited. The pages write `{{ kura.tag }}` (`v0.1.1`) and
`{{ kura.version }}` (`0.1.1`), which `docs-hooks/version.py` replaces when the site is built. Read
on GitHub, a page shows the placeholder: it stands for the latest tag of the repository.

The `check` workflow fails when the manifests differ, and on a pushed tag when the tag is not `v`
followed by their version (`lune run release -- --check --tag v0.1.1`).
