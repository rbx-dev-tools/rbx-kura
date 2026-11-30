# rbx-playerdata

A player-data library for Roblox, meant for all of the owner's games. Public repository: everything committed here is visible to anyone.

## Where the decisions live

- `docs/requirements.md` is the source of truth: every guarantee, how it is kept, which test proves it, and which games it applies to (a core every game uses, modules a game turns on). A change of design starts as a change there.
- The research behind it (16 libraries read in their code, an independent counter-review, distributed-systems and game-backend literature) is in the owner's private notes, `roblox/donnees/`. Read the relevant library note before copying an idea from it, and credit it.
- Follow the conventions of the voxel-engine repository (`CLAUDE.md` and `docs/architecture.md` there), which are the reference for every Roblox project of the owner: one function per file, types in `*Types.luau` that return nil, constants in `*Format.luau`, specs next to their file as `<name>.spec.luau`, strict Luau with no unexplained cast, files under 300 lines.

## How work is done here

- **Prove before building.** The fault-injection bench (deterministic simulation in Lune) comes first; a feature is done when its scenario and invariants pass, not when it compiles.
- **Never run untrusted code.** Third-party repositories studied for ideas are cloned outside this tree and only read.
- **Third-party code** that lands here keeps its license notice, and gets its section in `THIRD-PARTY.md` (what was taken, what changed, the full license text) in the same commit. DataStore2's license forbids reuse on our terms: take ideas from it, never code.
- **Heavy runs** (long simulation sweeps, mutation testing, Studio, real-server trials) go to the owner's second PC through the global `pc2` skill, never on the coordinator's PC.

## Public repository rules

- Nothing that identifies the owner: no personal name, no local absolute path, no real place, universe, group or user id, no real log file name. Tests use made-up ids of the right shape (`1234567890`).
- **Commit messages are conventional commits**, checked by `committed` with `committed.toml` (the same file as the owner's other repositories): `type(scope): subject`, lower case, imperative, no final period, 80 characters at most; types feat, fix, perf, refactor, docs, test, chore, style, ci, build, revert; scope = the folder or component (`bench`, `fakes`, `core`, `spec`, `ci`). Merge commits too (`chore(merge): ...`). No WIP or fixup commits. Check a message with `committed --commit-file <file>` before committing.
- Commits use the global git identity as is. No `Co-Authored-By`, no session link, no mention of an assistant in commits, tags or pull requests.
- Never use the em dash character in any text of this repository.
- English for everything committed (code, docs, commit messages).
