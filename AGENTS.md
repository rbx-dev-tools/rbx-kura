# rbx-playerdata

A player-data library for Roblox, meant for all of the owner's games. Public repository: everything committed here is visible to anyone.

## Where the decisions live

- `docs/requirements.md` is the source of truth: every guarantee, how it is kept, which test proves it, and which games it applies to (a core every game uses, modules a game turns on). A change of design starts as a change there.
- The research behind it (16 libraries read in their code, an independent counter-review, distributed-systems and game-backend literature) is in the owner's private notes, `roblox/donnees/`. Read the relevant library note before copying an idea from it, and credit it.
- Follow the conventions of the voxel-engine repository (`CLAUDE.md` and `docs/architecture.md` there), which are the reference for every Roblox project of the owner: one function per file, types in `*Types.luau` that return nil, constants in `*Format.luau`, specs next to their file as `<name>.spec.luau`, strict Luau with no unexplained cast.

## Code conventions, checked at every review

Every branch is reviewed against this list before it is merged; a green report is not a review.

- **A field with a fixed set of values is a union of string literals**, never a plain `string`: reasons, kinds, states, outcomes, phases. A state machine is one `phase` union, never several booleans. A match on it ends with `exhaustiveMatch` (`src/libraries/exhaustiveMatch.luau`, a function taking `never`); the old solver only narrows the tag, so pass `x.kind`, never the table.
- **One definition per type**, in a `*Types.luau`; a module imports what the core already defines (`src/PlayerDataTypes.luau`) instead of redefining it. No type exported from a function file.
- **One function per file**, and no duplicate helper: look in `src/libraries/` and `bench/libraries/` before writing one, and put a generic helper there.
- **Strict under both type solvers**: the old one and LuauSolverV2 (games of the owner use each). No type functions, no `read` property modifiers. `const` declarations and explicit instantiation (`f<<T>>(...)`) are allowed: they were forbidden only because Lune 0.10.4 could not parse them, and Lune 0.11.2, luau-lsp 1.69.0 under both solvers, stylua 2.6.0 and selene 0.33.0 all accept them. Prefer `<<T>>` where it removes an annotation, as in `playerData.slice<<Coins>>({ key = "coins", default = { balance = 0 } })`. No `:: any` and no `any` in a public type unless a comment on the line says which fact Luau cannot express; narrow from `unknown` at every boundary.
- **Pure where the contract says pure**: operations, migrations and codecs take what they need as arguments and never yield.
- **Errors keep their stack**: capture with `xpcall` and `debug.traceback` inside the handler, never after `pcall` returns.
- **File length**: aim under 300 lines, and split a file past 500 before adding to it. Between the two, split only when it makes the code clearer (a spec moved next to the file it tests, a function that has its own name); never split a coherent file just to meet a count.
- **Measured platform facts go to section 0 of `docs/requirements.md`** with the run that measured them, the one place every agent reads, never only in a report.

## How work is done here

- **Iterate fast, verify heavy in the background.** A change ships with its unit specs (`lune run spec`, analysis under both solvers, lints: minutes), gets one read of its diff, and merges. The heavy checks (40-seed sweeps, mutation testing, real-server suites, TLA+ models, multi-reviewer reviews) never block a merge: they run in the background, on GitHub Actions where possible, and what they find is fixed in the next iteration.
- **Full verification before production.** Before a published game with real players moves to a new version of the library, that version gets the full heavy pass: sweeps, real-server suite, review of what changed since the last verified version. Data lost in production cannot be recovered.
- **Never run untrusted code.** Third-party repositories studied for ideas are cloned outside this tree and only read.
- **Third-party code** that lands here keeps its license notice, and gets its section in `THIRD-PARTY.md` (what was taken, what changed, the full license text) in the same commit. DataStore2's license forbids reuse on our terms: take ideas from it, never code.
- **Heavy runs** that cannot go to GitHub Actions (Studio, long local runs) go to the owner's second PC through the global `pc2` skill, never on the coordinator's PC.

## Public repository rules

- Nothing that identifies the owner: no personal name, no local absolute path, no real place, universe, group or user id, no real log file name. Tests use made-up ids of the right shape (`1234567890`).
- **Commit messages are conventional commits**, checked by `committed` with `committed.toml` (the same file as the owner's other repositories): `type(scope): subject`, lower case, imperative, no final period, 80 characters at most; types feat, fix, perf, refactor, docs, test, chore, style, ci, build, revert; scope = the folder or component (`bench`, `fakes`, `core`, `spec`, `ci`). Merge commits too (`chore(merge): ...`). No WIP or fixup commits. Check a message with `committed --commit-file <file>` before committing.
- Commits use the global git identity as is. No `Co-Authored-By`, no session link, no mention of an assistant in commits, tags or pull requests.
- Never use the em dash character in any text of this repository.
- English for everything committed (code, docs, commit messages).
