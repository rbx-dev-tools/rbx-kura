# Contributing

The checks a change has to pass are in [`docs/bench.md`](docs/bench.md), and the rules of the code
in [`AGENTS.md`](AGENTS.md).

## The public API

`bench/api/kura.api.txt` lists every name a game can reach: each type the entries export (the
core and each module), each member of a table type, and each value they return, with what it is.
`lune run api` fails when the code differs from it, and so does `lune run spec`. After a change
of the public API, run `lune run api -- --write` and commit the file with the change, so the diff
of the pull request shows what a game sees change.

The file has two sections: `stable`, which the promise covers, and `internal` (`store.host`,
`Kura.plugin`, the types only a module needs), which may change in any 1.x, the modules of the same
release following. `lune run release` refuses a removal or a rename in the stable section only.

What a version may change (the stability promise, `docs/requirements.md`, A35):

- a patch (`1.0.x`) fixes a bug and changes no line of the snapshot;
- a minor version (`1.x.0`) adds lines, never removes or renames one;
- only a major version (`2.0.0`) removes or renames a name. `lune run release` refuses a release
  whose snapshot lacks a name of the last tag's, unless the major number goes up.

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
