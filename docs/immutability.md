# Writing operations without mutation: a study

**Status:** a study for the owner's decision, not a design change. Nothing here is library code;
the scripts that produced the numbers are under `bench/immutability/`, and the Luau facts it rests
on are a conformance case (`bench/conformance/cases/luauTableSemantics.luau`). It refers to
requirements version 6 and to section 9.1 of [`design.md`](design.md). The measures on
the real engine are in section 5.5 (run of 30/11/2026, two Roblox servers, every measure taken).

## Contents

- [1. The question](#1-the-question)
- [2. What compares values afterwards](#2-what-compares-values-afterwards)
- [3. The options](#3-the-options)
- [4. Method](#4-method)
- [5. Results](#5-results)
- [6. Protection against forgetting and against mutation in place](#6-protection-against-forgetting-and-against-mutation-in-place)
- [7. Writing comfort: three operations in each option](#7-writing-comfort-three-operations-in-each-option)
- [8. Types under both solvers](#8-types-under-both-solvers)
- [9. A draft in Luau: what raises and what stays silent](#9-a-draft-in-luau-what-raises-and-what-stays-silent)
- [10. Prior art](#10-prior-art)
- [11. Recommendation](#11-recommendation)

## 1. The question

Today `run(data, args)` gets the slice's current value and must return a new value without
changing the one it got (design 9.1). The developer writes the `table.clone` calls along the path
they change. A forgotten clone is caught only where values are deep-frozen: in Studio and in tests.
In production the old value is changed in place, silently.

The owner wants operations that are easy to write and safe from a forgotten clone, at a cost that
does not ruin big slices (an inventory of 2 000 realistic items). A deep copy before every run was
refused as the default for big slices. The owner suggested a mix: a deep copy by default, manual
clones allowed where needed. The difficulty is in what compares values afterwards.

## 2. What compares values afterwards

Five parts of the library and of the game look at the old and the new value of a slice. Each one
needs two properties: **the old value is not changed** by the run, and **an untouched table keeps
its identity** in the new value.

| Who | What it compares | Needs the old value intact | Needs identity of untouched tables |
|---|---|---|---|
| Totals and uniques (A3, A4, `runOperation`) | `measureTotals(old)` and `measureTotals(new)` | yes: a forgotten clone makes `old` and `new` agree, and an exit of value goes unseen (spec `manualOps.spec.luau`) | no for a full pass; yes for any cache or incremental total (section 5.3) |
| `changed`, the game's stores, React | `old ~= new` per subtable, by reference | yes: `changed` hands out `old` | yes: if every table is new, everything looks changed, and every row re-renders |
| The save snapshot (6.2) | nothing: it holds references to the slices while `UpdateAsync` yields | yes: an operation during the yield must not change what is being written | no |
| The audit (11.5) | the deltas and the totals after, from `runOperation` | as the totals | as the totals |
| Transactions (11.4) | the future value of a reserved slice, kept beside the current one until the decision | yes: "an abort has nothing to undo" holds only if computing the future did not touch the current value | for memory: the future shares the untouched part of the current value instead of doubling it |

So the old value must never change, in production too: three guarantees (exits of value, the save,
the abort of a transaction) rest on it, and today they rest on the developer's care alone outside
Studio. Identity of untouched tables is what makes observers, caches and React cheap.

## 3. The options

- **A. Manual clones, frozen everywhere.** The developer clones along the path they change (as
  today). Every value handed out is deep-frozen, in production too, so a forgotten clone raises at
  once and the operation changes nothing. The library's `deepFreeze` stops at a table that is
  already frozen, so freezing a new value costs only its new tables (the old ones are frozen).
  - **A with helpers** (Sift-style `set`, `setIn`, `insert`): the same clones, written by
    functions. Same cost as A. In Luau the path helpers lose the types (a path `{ "items", 3,
    "durability" }` cannot be typed without type functions, which the library may not use); typed
    one-level helpers save little over `table.clone`. Not measured separately.
- **B. Deep copy, change in place, restore sharing.** The run gets a private deep copy and changes
  it freely. Then a structural comparison gives back the old table for every subtree that came out
  equal. Measured in three forms:
  - **B**: comparison by position (new `items[5]` against old `items[5]`);
  - **B-origin**: the copy remembers which old table each new table copies, and the comparison
    restores by origin, so an item that moved (a swap, a removal that shifts the array) gets its
    identity back. This form was added by the study; it is the one to use if B is chosen;
  - **B-noshare**: no comparison, every table is new (to show what the comparison buys).
- **C. Copy-on-write draft, in the manner of Immer.** The run gets a proxy; only the tables on a
  touched path are copied, and sharing is kept by construction. A study implementation is in
  `bench/immutability/draft/` (section 9 lists its traps).
- **D. A choice per slice**, with a per-operation override, between the above (section 11).

## 4. Method

- **Slices.** Coins (`{ balance }`); 50 quests (`{ progress, goal, done, claimed, rewards }`); an
  inventory of 2 000 items drawn from a seeded source (`fixtures/makeInventory.luau`, seed 1234).
  An item is `{ id, kind, count, durability?, maxDurability?, enchantments = { {name, level} },
  bonuses = { stat = n }, modifiers = { {stat, amount, source} }, createdAt, origin = { source,
  place } }`. The mix: 45 % stackables, 30 % tools (half of them worn), 23 % equipment with 1 to 4
  bonuses, 0 to 3 enchantments and 0 to 2 modifiers, 2 % big items with 4 to 8 enchantments and 20
  to 40 modifiers. The inventory holds **12 349 tables**.
- **Operations** (`styles/`): wear one tool, add a bonus, add an enchantment, stack into a stack,
  split a stack, move an item between two slots (a swap), remove one item (the array shifts), add
  one item, and repair every tool (about 300 items change). On coins: earn. On quests: progress
  one. Each is written once per style: `manualOps` (A), `mutableOps` (B), `draftOps` (C, which
  differs from B only where the `table` library writes).
- **Runners** (`measure/createRunners.luau`). Each option takes the old value (deep-frozen, as the
  library holds it), runs the operation, and deep-freezes what is new, as the library would before
  handing it out. `A-nofreeze` is A without the freeze: what production does today.
- **Correctness first** (`lune run spec -- immutability`, 15 specs): every option gives the same
  value as a plain change of a deep copy, for every operation; the old value is unchanged; A,
  B-origin and C keep every untouched item; an operation that changes nothing gives back the old
  value itself in A, B and C.
- **Shape** (section 5.1): the tables a new value holds that the old one did not (counted exactly
  by identity, `collectTables`), and the items an identity observer sees changed (`countChanged`).
- **Time** (sections 5.2 and 5.5): `os.clock` around batches of runs from the same old value. The
  batch is chosen once per measure so that a round lasts about 20 ms, then 2 untimed rounds and 21
  timed ones; the report gives the median round in microseconds per operation, with half the
  interquartile range. Luau cannot force a collection (`collectgarbage` only counts), so each round
  pays for the garbage it makes, which is fair: so would a server. Allocations are given as tables,
  not bytes, for the same reason. Every option is timed with the production freeze and without it
  (`A-nofreeze`, `B-origin-nofreeze`, `B-nofreeze`, `C-nofreeze`). The tables of sections 5.1 to
  5.3 were taken with the first version of the script (fixed batches of 2 000, 40 and 8 runs, 15
  rounds, `B-noshare` timed, no unfrozen B or C); section 5.5 uses the method above, in Lune and
  on the engine alike.
- **One source for both runtimes.** The pass in Lune and the tasks on Roblox servers run the same
  driver (`measure/runStudy.luau`) over the same modules: the plan of measures
  (`measure/buildPlan.luau`), the timed round (`measure/timeRound.luau`), the operations and the
  fixtures. Only the way the modules are loaded differs.
- **Machine and runtime.** Sections 5.1 to 5.4: Lune 0.10.4 (Luau without native code
  generation), one run through the owner's heavy-job queue, on a desktop CPU. Absolute numbers are
  this machine's; the ratios are what to read. Section 5.5: Roblox servers, as they are and with
  `--!native`, read against a Lune pass on the same CI runner.
- **To reproduce:** `lune run immutability` (a minute or two; `-- quick` for 3 rounds). The
  report lands in `bench-out/immutability/lune/results.md`. On the engine: section 5.5.

## 5. Results

Sections 5.1 to 5.4 are Lune only: the full pass of `lune run immutability` at commit `bdad466`, 15
rounds, 102 seconds. The machine ran
two other CPU jobs at the same time, so a median can move by a third from one run to the next (an
earlier 3-round pass gave 69 µs for A's wear and 92 µs for C's); read orders of magnitude and
ratios, not the last digit. Inventory: 2 000 items, 12 349 tables, built in 4 ms; its first deep
freeze (at load) takes 1.3 ms.

### What the script prints

The shape table gives, for each operation, the tables the new value holds that the old one did not
(the retained allocations, exact), then the items an identity observer sees changed, for A and C
(always equal, checked by the script) / B-origin / B / B-noshare, and the drafts C made. B and
B-origin also make and drop one deep copy of all 12 349 tables at every operation.

### 5.1 Shape of the new value (inventory of 2 000 items)

| operation | new tables kept: A, C / B-origin / B / B-noshare | items seen changed: A, C / B-origin / B / B-noshare | drafts made (C) |
|---|---|---|---|
| wear | 3 / 3 / 3 / 12349 | 1 / 1 / 1 / 2000 | 3 |
| addBonus | 4 / 4 / 4 / 12349 | 1 / 1 / 1 / 2000 | 4 |
| addEnchantment | 5 / 5 / 5 / 12350 | 1 / 1 / 1 / 2000 | 4 |
| stack | 3 / 3 / 3 / 12349 | 1 / 1 / 1 / 2000 | 3 |
| split | 4 / 4 / 8 / 12350 | 2 / 2 / 2 / 2001 | 7 |
| move | 2 / 2 / 11 / 12349 | 2 / 2 / 2 / 2000 | 4 |
| remove | 2 / 2 / 4224 / 12344 | 1000 / 1000 / 1000 / 1999 | 2 |
| add | 8 / 8 / 8 / 12355 | 1 / 1 / 1 / 2001 | 2 |
| repairAll | 322 / 322 / 322 / 12349 | 320 / 320 / 320 / 2000 | 2002 |

### 5.2 Time of one operation, microseconds (median of the rounds)

| slice, operation | A | A-nofreeze | B | B-origin | B-noshare | C |
|---|---|---|---|---|---|---|
| coins, earn | 0.1 | 0.0 | 0.3 | 0.3 | 0.2 | 1.3 |
| quests (50), progress one | 2.6 | 0.7 | 56.5 | 60.8 | 76.2 | 9.3 |
| inventory (2 000), wear | 106.2 | 9.5 | 4609.5 | 7563.0 | 5794.4 | 152.2 |
| inventory (2 000), addBonus | 109.0 | 11.8 | 7792.3 | 5773.6 | 6864.9 | 151.6 |
| inventory (2 000), addEnchantment | 109.9 | 12.4 | 7586.0 | 9247.2 | 6103.9 | 156.4 |
| inventory (2 000), stack | 109.3 | 11.6 | 4512.5 | 5455.9 | 3907.2 | 87.8 |
| inventory (2 000), split | 67.1 | 9.4 | 4465.7 | 5365.3 | 6768.2 | 162.5 |
| inventory (2 000), move | 109.6 | 11.2 | 7828.8 | 7725.8 | 6941.2 | 147.5 |
| inventory (2 000), remove | 109.6 | 13.9 | 8288.4 | 7812.6 | 5322.2 | 134.7 |
| inventory (2 000), add | 68.7 | 10.7 | 4457.6 | 5340.8 | 6912.6 | 148.5 |
| inventory (2 000), repairAll | 423.1 | 153.8 | 8132.5 | 9532.1 | 6835.9 | 2115.6 |

### 5.3 Comparisons after the operation, microseconds (median)

| comparison | time |
|---|---|
| totals and uniques, full pass on old and new (today) | 177.6 |
| materials total cached per item, old and new, after a wear (cache cost only: 36.6 minus a wear 9.5) | 27.1 |
| identity diff of the 2 000 slots (an observer, a store) | 18.9 |



### 5.4 Reading

- **Shape.** A, C and B-origin keep exactly the same tables: three new tables to wear a tool (the
  root, the item list, the item), 322 to repair 320 tools. Positional B loses sharing as soon as
  something moves: 11 new tables after a swap, **4 224** after one removal (every shifted item is
  kept as a copy). B-noshare makes everything new, and every observer sees all 2 000 items
  changed. After a removal every option shows 1 000 items "changed" to a positional diff: the
  slots shifted, the items did not.
- **Time, small slices.** On coins every option is under 2 µs. On 50 quests A takes 2.6 µs, C 9 µs,
  a deep copy 57 to 76 µs.
- **Time, the inventory.** A takes 67 to 110 µs per operation, of which 9 to 14 µs are the clones
  (A-nofreeze) and the rest the production freeze, which has to look at each of the 2 000 slots of
  the new item list to find them frozen. C takes 88 to 163 µs, about 0.8 to 2.4 times A. Every
  deep copy takes **3.9 to 9.5 ms**, 40 to 90 times A; restoring sharing (B, B-origin against
  B-noshare) is lost in the noise of the copy itself.
- **Bulk.** Repairing every tool: A 0.42 ms, C 2.1 ms (2 002 drafts, one per item read), a deep
  copy 6.8 to 9.5 ms.
- **Comparisons.** The full pass of the totals and uniques on the old and the new inventory costs
  178 µs, more than A's whole operation. A cache per item table costs 27 µs. An identity diff of
  the 2 000 slots costs 19 µs.

### 5.5 On the real engine

**What they show.** The engine keeps every ranking Lune gave. A deep copy of the 2 000 item
inventory costs 4.5 to 6.4 ms an operation (3.7 to 5.4 ms with `--!native`), against 3.6 µs for
manual clones without the freeze and about 90 µs with it (about 70 µs native). The freeze is
what an operation on the inventory costs: it walks the 2 000 children of the cloned map to stop
at each frozen one. The draft is never better than manual clones with the freeze. The totals'
full pass (235 µs) costs more than any single-item operation; cached per item table it is 36 µs.
Native code generation gains 10 to 30 %, never an order of magnitude. Every Luau table fact held
the same on Lune, on the engine and natively, down to the error texts. Everything above comes from
Lune, on a desktop shared with other jobs (about 30 % noise); the tables below are written by a
script from the run's results.

**What runs.** `lune run immutability -- cloud`, the job `real-immutability` of
`.github/workflows/conformance.yml`, builds a place that holds the study's modules twice: as they
are, under `ServerStorage.immutability.plain`, and with `--!native` as their first line, under
`ServerStorage.immutability.native`. The two copies differ by that line only
(`bench/cloud/immutPlaceFiles.luau`); the files are every module the driver reaches through its
requires (`bench/cloud/collectSources.luau`), nothing else. The place is saved as a version of the
private test experience, not published, and two Luau execution tasks run one after the other, each
on a server of its own (`bench/cloud/task/immutability.luau`). Each task hands both copies to the
driver of the Lune pass, which:

1. builds the slices in each copy (seed 1234), and records their size, so a copy that built
   something else shows;
2. times a numeric loop in each copy: native code runs such a loop several times faster, so when
   the plain loop is not at least 1.3 times slower than the native one, the report says native
   code generation did not take effect and that the native columns measure the interpreter;
3. runs the Luau table case (`luauTableSemantics`: a frozen table with metamethods, `__newindex`
   on a frozen proxy, `table.insert` and the raw functions, `__iter`, `__len`, the clone of a
   frozen table, freezing a frozen table) through a helper that records each fact on its own,
   with what was seen, instead of stopping at the first that does not hold;
4. counts the shape of every operation (it must match Lune's exactly);
5. times every measure: the 11 rows of section 5.2 under the 8 options, and the 4 comparisons
   (the totals' full pass, the totals cached per item table, a wear alone, an identity diff). The
   batch is chosen on the plain copy and used for both; the plain and native rounds alternate,
   in the other order every other round, so both meet the same server state. No measure starts
   later than 230 seconds into a task, and the report says when one was left out.

**What a game gets by default.** A script on a Roblox server runs as interpreted bytecode unless it
opts in with `--!native` at its top (or `@native` on a function). The plain columns are what a game
gets by default, the native ones what it gets by opting in. The library's modules carry no
directive today.

**Allocations.** Luau on Roblox exposes the size of the heap (`gcinfo`, `collectgarbage("count")`)
but no count of allocations, and no way to stop or force the collector (`collectgarbage` accepts
only `"count"` there). The report gives the growth of the heap per operation, the largest round,
which is a lower bound: the collector runs inside rounds. In Lune the deep copies read anywhere
between 0 and 2 MB per operation from one round to the next, so read that table as an order of
magnitude at most; the exact count of tables made and kept is the shape table.

**Data stores.** The suite touches none, so a run leaves nothing to delete.

**How to fill this section.** The coordinator dispatches the job, downloads its artifact and runs
the report, which writes the tables between the two markers below (and
`bench-out/immutability/report.md`):

```sh
gh workflow run conformance --ref study/immutability -f suite=immutability
gh run list --workflow conformance --branch study/immutability --limit 1
gh run download <run id> -n immutability-results -D bench-out/immutability/downloaded
lune run immutability -- report bench-out/immutability/downloaded
```

The artifact holds the run on the engine (`cloud/results.json`) and a Lune pass taken by the same
job on the CI runner (`lune/results.json`), which gives the Lune column. Offline, `lune run
immutability -- simulate` runs what the tasks run, in Lune (its native column measures nothing,
and its report says so), and `-- place` builds the place without saving it.

<!-- engine-results:begin -->

#### Runs

- Lune: Lune 0.10.4+694, 21 rounds, inventory of 2000 items and 12349 tables.
  - task 1: 45 s of measures, every measure taken
- Engine (Roblox servers): Luau, 21 rounds, inventory of 2000 items and 12349 tables.
  - task 1: 80 s of measures, every measure taken
  - task 2: 80 s of measures, every measure taken
  - task 1 COMPLETE in 82 s; task 2 COMPLETE in 83 s
- Native probe (a numeric loop): 12.9 ms plain, 8.3 ms with `--!native`, ratio 1.54: native code generation took effect.

#### Time of one operation, microseconds (median ±half the interquartile range)

| Lune: slice, operation | A | A-nofreeze | B-origin | B-origin-nofreeze | B | B-nofreeze | C | C-nofreeze |
|---|---|---|---|---|---|---|---|---|
| coins, earn | 0.11 ±1% | 0.05 ±5% | 0.27 ±2% | 0.18 ±1% | 0.24 ±2% | 0.15 ±3% | 1.09 ±1% | 0.98 ±1% |
| quests (50), progress one | 2.56 ±1% | 0.90 ±2% | 47.7 ±3% | 46.1 ±2% | 44.1 ±1% | 43.7 ±2% | 4.50 ±0% | 2.84 ±1% |
| inventory (2 000), wear | 49.5 ±0% | 11.5 ±1% | 4717 ±4% | 4720 ±4% | 3765 ±2% | 3787 ±4% | 68.0 ±2% | 19.1 ±1% |
| inventory (2 000), addBonus | 50.6 ±0% | 1.49 ±0% | 5181 ±7% | 5074 ±3% | 3767 ±5% | 3867 ±2% | 68.8 ±1% | 19.9 ±1% |
| inventory (2 000), addEnchantment | 50.5 ±1% | 1.27 ±3% | 5133 ±6% | 5325 ±3% | 4294 ±3% | 4172 ±3% | 69.8 ±1% | 19.9 ±1% |
| inventory (2 000), stack | 50.6 ±2% | 1.33 ±1% | 5260 ±4% | 5258 ±5% | 3675 ±2% | 3651 ±4% | 69.0 ±1% | 18.9 ±2% |
| inventory (2 000), split | 50.9 ±1% | 1.20 ±3% | 4779 ±2% | 4888 ±3% | 3791 ±2% | 3693 ±3% | 72.1 ±1% | 22.2 ±1% |
| inventory (2 000), move | 50.0 ±1% | 1.13 ±1% | 6145 ±3% | 5458 ±10% | 3908 ±2% | 3677 ±1% | 68.4 ±1% | 19.8 ±1% |
| inventory (2 000), remove | 50.7 ±0% | 2.34 ±0% | 5365 ±8% | 5027 ±7% | 4422 ±8% | 3952 ±4% | 104.7 ±1% | 61.4 ±1% |
| inventory (2 000), add | 51.5 ±1% | 1.30 ±1% | 4857 ±3% | 4660 ±3% | 3789 ±1% | 3673 ±2% | 68.7 ±4% | 19.5 ±1% |
| inventory (2 000), repairAll | 219.5 ±0% | 82.2 ±5% | 4872 ±1% | 4935 ±3% | 4212 ±2% | 3940 ±3% | 1457 ±3% | 1478 ±6% |

| engine: slice, operation | A | A-nofreeze | B-origin | B-origin-nofreeze | B | B-nofreeze | C | C-nofreeze |
|---|---|---|---|---|---|---|---|---|
| coins, earn | 0.22 ±16% | 0.08 ±15% | 0.42 ±13% | 0.26 ±16% | 0.37 ±16% | 0.23 ±16% | 1.49 ±23% | 1.49 ±14% |
| quests (50), progress one | 3.30 ±17% | 0.47 ±19% | 58.1 ±18% | 56.9 ±21% | 58.2 ±17% | 51.7 ±17% | 6.44 ±12% | 4.12 ±12% |
| inventory (2 000), wear | 91.8 ±17% | 3.66 ±21% | 6246 ±15% | 5430 ±13% | 5187 ±9% | 5123 ±11% | 131.6 ±15% | 39.6 ±8% |
| inventory (2 000), addBonus | 91.5 ±20% | 3.61 ±20% | 5827 ±12% | 5809 ±12% | 4627 ±15% | 5155 ±8% | 132.0 ±18% | 40.4 ±7% |
| inventory (2 000), addEnchantment | 94.5 ±20% | 3.63 ±21% | 5556 ±13% | 5553 ±13% | 4644 ±20% | 4960 ±16% | 126.7 ±18% | 39.0 ±8% |
| inventory (2 000), stack | 90.9 ±23% | 3.96 ±17% | 5797 ±9% | 5562 ±16% | 4543 ±15% | 4447 ±19% | 126.9 ±15% | 41.1 ±6% |
| inventory (2 000), split | 91.9 ±17% | 3.78 ±19% | 5669 ±10% | 6064 ±17% | 5300 ±15% | 5030 ±21% | 128.3 ±18% | 43.2 ±11% |
| inventory (2 000), move | 88.6 ±19% | 3.41 ±21% | 5914 ±11% | 5766 ±13% | 4801 ±26% | 4605 ±22% | 124.2 ±16% | 39.6 ±10% |
| inventory (2 000), remove | 105.1 ±17% | 3.67 ±21% | 5853 ±15% | 5906 ±15% | 5613 ±21% | 4415 ±18% | 203.4 ±18% | 116.0 ±17% |
| inventory (2 000), add | 91.7 ±21% | 3.77 ±20% | 5730 ±15% | 5843 ±18% | 5002 ±19% | 4509 ±21% | 141.2 ±14% | 39.3 ±8% |
| inventory (2 000), repairAll | 338.6 ±21% | 96.7 ±27% | 6387 ±12% | 6352 ±13% | 5281 ±16% | 4701 ±17% | 2054 ±18% | 1770 ±19% |

Between the servers: the slower task's median over the faster one's is 1.41 for the median cell, 1.74 at most (inventory (2 000), repairAll, A-nofreeze).

| engine --!native: slice, operation | A | A-nofreeze | B-origin | B-origin-nofreeze | B | B-nofreeze | C | C-nofreeze |
|---|---|---|---|---|---|---|---|---|
| coins, earn | 0.21 ±15% | 0.08 ±14% | 0.37 ±14% | 0.23 ±15% | 0.34 ±16% | 0.20 ±16% | 1.37 ±21% | 1.39 ±13% |
| quests (50), progress one | 2.50 ±17% | 0.47 ±20% | 46.9 ±19% | 45.4 ±23% | 49.2 ±19% | 41.5 ±19% | 5.31 ±15% | 3.45 ±16% |
| inventory (2 000), wear | 68.4 ±19% | 3.66 ±20% | 5133 ±12% | 4496 ±16% | 4361 ±15% | 4397 ±13% | 88.7 ±17% | 24.2 ±12% |
| inventory (2 000), addBonus | 69.8 ±20% | 3.66 ±19% | 4914 ±16% | 4876 ±11% | 3734 ±18% | 4293 ±11% | 89.2 ±18% | 24.9 ±10% |
| inventory (2 000), addEnchantment | 69.4 ±16% | 3.61 ±21% | 4731 ±15% | 4728 ±15% | 3829 ±24% | 3874 ±19% | 85.1 ±19% | 23.6 ±13% |
| inventory (2 000), stack | 65.8 ±20% | 4.11 ±17% | 4753 ±11% | 4881 ±19% | 3729 ±20% | 3663 ±24% | 89.3 ±17% | 25.2 ±10% |
| inventory (2 000), split | 72.3 ±17% | 3.82 ±18% | 4708 ±12% | 5021 ±22% | 4496 ±18% | 3813 ±26% | 90.2 ±22% | 26.8 ±17% |
| inventory (2 000), move | 66.5 ±20% | 3.44 ±20% | 5104 ±12% | 4803 ±12% | 4003 ±29% | 3748 ±26% | 86.4 ±19% | 24.2 ±15% |
| inventory (2 000), remove | 69.5 ±21% | 3.64 ±21% | 4864 ±19% | 4934 ±19% | 4755 ±27% | 3769 ±22% | 144.8 ±21% | 77.4 ±25% |
| inventory (2 000), add | 69.3 ±21% | 3.72 ±22% | 4749 ±17% | 4725 ±21% | 4617 ±20% | 3801 ±25% | 89.5 ±18% | 24.2 ±12% |
| inventory (2 000), repairAll | 267.8 ±22% | 84.6 ±29% | 5282 ±11% | 5397 ±13% | 4230 ±18% | 4238 ±18% | 1618 ±20% | 1491 ±24% |

Between the servers: the slower task's median over the faster one's is 1.46 for the median cell, 1.79 at most (inventory (2 000), repairAll, A-nofreeze).

#### How the sources compare

| engine over Lune | mean ratio | smallest | largest | rows |
|---|---|---|---|---|
| A | 1.76 | 1.29 | 2.08 | 11 |
| A-nofreeze | 1.68 | 0.32 | 3.16 | 11 |
| B-origin | 1.19 | 0.96 | 1.57 | 11 |
| B-origin-nofreeze | 1.18 | 1.04 | 1.43 | 11 |
| B | 1.29 | 1.08 | 1.54 | 11 |
| B-nofreeze | 1.27 | 1.12 | 1.60 | 11 |
| C | 1.74 | 1.36 | 2.05 | 11 |
| C-nofreeze | 1.81 | 1.20 | 2.18 | 11 |

| engine --!native over engine | mean ratio | smallest | largest | rows |
|---|---|---|---|---|
| A | 0.76 | 0.66 | 0.97 | 11 |
| A-nofreeze | 0.99 | 0.88 | 1.04 | 11 |
| B-origin | 0.84 | 0.81 | 0.89 | 11 |
| B-origin-nofreeze | 0.84 | 0.80 | 0.90 | 11 |
| B | 0.84 | 0.80 | 0.92 | 11 |
| B-nofreeze | 0.83 | 0.76 | 0.90 | 11 |
| C | 0.72 | 0.63 | 0.92 | 11 |
| C-nofreeze | 0.68 | 0.61 | 0.93 | 11 |

#### Comparisons after an operation, microseconds (median)

| comparison | Lune | engine | engine --!native |
|---|---|---|---|
| totals and uniques, full pass on old and new (today) | 190.3 | 234.6 | 186.4 |
| a wear (A-nofreeze), then the materials total cached per item on old and new | 29.1 | 36.0 | 28.0 |
| a wear (A-nofreeze) alone | 1.27 | 4.18 | 3.71 |
| identity diff of the 2 000 slots (an observer, a store) | 14.1 | 35.1 | 16.5 |

#### Heap growth per operation, KB (largest round, a lower bound of the allocations)

| Lune: KB per operation | A | A-nofreeze | B-origin | B-origin-nofreeze | B | B-nofreeze | C | C-nofreeze |
|---|---|---|---|---|---|---|---|---|
| coins, earn | 0.01 | 0.01 | 0.02 | 0.02 | 0.00 | 0.01 | 0.15 | 0.07 |
| quests (50), progress one | 2.34 | 2.34 | 26.4 | 3.51 | 7.04 | 3.76 | 0.18 | 0.33 |
| inventory (2 000), wear | 32.7 | 32.7 | 2223 | 2223 | 673.4 | 796.3 | 2.36 | 2.15 |
| inventory (2 000), addBonus | 32.6 | 32.6 | 2223 | 2223 | 1711 | 512.0 | 10.5 | 2.14 |
| inventory (2 000), addEnchantment | 32.6 | 0.10 | 2223 | 2223 | 640.8 | 714.2 | 9.27 | 1.10 |
| inventory (2 000), stack | 32.5 | 32.5 | 2223 | 2223 | 636.0 | 668.6 | 7.85 | 2.09 |
| inventory (2 000), split | 32.8 | 1.86 | 2224 | 444.6 | 887.4 | 677.2 | 7.57 | 2.43 |
| inventory (2 000), move | 32.2 | 32.2 | 1112 | 2223 | 698.2 | 1711 | 7.70 | 2.47 |
| inventory (2 000), remove | 32.2 | 32.2 | 1112 | 2223 | 1711 | 766.8 | 6.71 | 4.90 |
| inventory (2 000), add | 32.9 | 0.30 | 2224 | 2224 | 542.0 | 924.4 | 8.42 | 1.68 |
| inventory (2 000), repairAll | 207.2 | 207.2 | 1112 | 2223 | 1711 | 891.2 | 397.6 | 426.0 |

| engine: KB per operation | A | A-nofreeze | B-origin | B-origin-nofreeze | B | B-nofreeze | C | C-nofreeze |
|---|---|---|---|---|---|---|---|---|
| coins, earn | 0.04 | 0.01 | 0.03 | 0.03 | 0.04 | 0.02 | 0.23 | 0.13 |
| quests (50), progress one | 0.29 | 0.12 | 8.31 | 6.45 | 3.28 | 4.69 | 0.48 | 0.31 |
| inventory (2 000), wear | 6.47 | 0.42 | 1112 | 1482 | 989.2 | 990.0 | 20.4 | 4.95 |
| inventory (2 000), addBonus | 6.17 | 0.42 | 1112 | 1482 | 969.8 | 994.0 | 20.2 | 5.90 |
| inventory (2 000), addEnchantment | 10.7 | 0.71 | 1482 | 1667 | 984.0 | 851.5 | 20.3 | 4.58 |
| inventory (2 000), stack | 16.8 | 0.60 | 1482 | 1482 | 1145 | 1013 | 18.0 | 5.76 |
| inventory (2 000), split | 10.7 | 0.59 | 1112 | 1112 | 955.2 | 634.3 | 17.9 | 3.86 |
| inventory (2 000), move | 4.81 | 0.27 | 1482 | 1482 | 1711 | 1043 | 18.8 | 6.08 |
| inventory (2 000), remove | 6.23 | 0.29 | 1668 | 1112 | 1711 | 881.0 | 15.7 | 20.0 |
| inventory (2 000), add | 4.06 | 0.13 | 1483 | 1162 | 788.3 | 1057 | 17.8 | 6.05 |
| inventory (2 000), repairAll | 35.3 | 6.63 | 1482 | 1112 | 1038 | 694.3 | 639.1 | 497.1 |

#### Shape of the new value (inventory of 2 000 items)

| operation | new tables kept: A / B-origin / B / B-noshare / C | items seen changed: A / B-origin / B / B-noshare / C | drafts made (C) |
|---|---|---|---|
| wear | 3 / 3 / 3 / 12349 / 3 | 1 / 1 / 1 / 2000 / 1 | 3 |
| addBonus | 4 / 4 / 4 / 12349 / 4 | 1 / 1 / 1 / 2000 / 1 | 4 |
| addEnchantment | 5 / 5 / 5 / 12350 / 5 | 1 / 1 / 1 / 2000 / 1 | 4 |
| stack | 3 / 3 / 3 / 12349 / 3 | 1 / 1 / 1 / 2000 / 1 | 3 |
| split | 4 / 4 / 8 / 12350 / 4 | 2 / 2 / 2 / 2001 / 2 | 7 |
| move | 2 / 2 / 11 / 12349 / 2 | 2 / 2 / 2 / 2000 / 2 | 4 |
| remove | 2 / 2 / 4224 / 12344 / 2 | 1000 / 1000 / 1000 / 1999 / 1000 | 2 |
| add | 8 / 8 / 8 / 12355 / 8 | 1 / 1 / 1 / 2001 / 1 | 2 |
| repairAll | 322 / 322 / 322 / 12349 / 322 | 320 / 320 / 320 / 2000 / 320 | 2002 |

Every task counted the same, and so did Lune.

#### The Luau table facts

| fact | Lune | engine | engine --!native |
|---|---|---|---|
| freeze twice | holds | holds | holds |
| freezing a frozen table raises | holds | holds | holds |
| a clone of a frozen table is not frozen | holds | holds | holds |
| freeze is shallow | holds | holds | holds |
| table.insert into a frozen table | holds | holds | holds |
| freezing a table whose metatable is locked | holds | holds | holds |
| cloning a table whose metatable is locked | holds | holds | holds |
| setmetatable on a frozen table | holds | holds | holds |
| a frozen proxy still calls __newindex for an absent key | holds | holds | holds |
| rawset on a frozen proxy | holds | holds | holds |
| table.insert on a frozen proxy | holds | holds | holds |
| table.sort on a frozen proxy | holds | holds | holds |
| table.remove on a frozen proxy removes nothing | holds | holds | holds |
| # goes through __len | holds | holds | holds |
| rawlen does not | holds | holds | holds |
| for k, v in t goes through __iter | holds | holds | holds |
| pairs does not | holds | holds | holds |
| ipairs does not | holds | holds | holds |
| next does not | holds | holds | holds |
| table.find does not | holds | holds | holds |
| table.concat does not | holds | holds | holds |
| rawget does not | holds | holds | holds |
| table.unpack does not | holds | holds | holds |
| a clone of a frozen proxy is not frozen | holds | holds | holds |
| and keeps its metatable | holds | holds | holds |
| the case ran to its end | holds | holds | holds |

Every source saw every fact the same way, down to the error texts.


<!-- engine-results:end -->

## 6. Protection against forgetting and against mutation in place

| | A today (frozen in Studio only) | A frozen everywhere | B, B-origin | C |
|---|---|---|---|---|
| Forgotten clone in Studio, tests | raises | raises | cannot happen: the run owns its copy | cannot happen: writes go through the draft |
| Forgotten clone in production | **silent**: the old value changes, the totals see no exit, the save snapshot and a transaction's current value can change under them | raises; the operation changes nothing | cannot happen | cannot happen |
| A game system mutating a value it read (`read`, `changed`) | silent in production | raises | silent in production unless values are frozen (they should be) | as B |
| Misuse that stays silent | none in Studio | none | none | `ipairs`, `next`, `table.find`, `table.concat`, `table.unpack`, `table.remove`, `rawget` on a draft (section 9) |
| A value kept past the run | harmless: values are immutable | harmless | harmless | a draft kept by a closure raises when used (revoked) |

The point of B and C is to make the clone impossible to forget. The point of freezing everywhere is
to make the forgotten clone loud. The second covers A at the price measured in 5.2 (A against
A-nofreeze); it also covers game systems that write into a value they read, which neither B nor C
covers by itself.

## 7. Writing comfort: three operations in each option

Wear one tool, add an enchantment, move an item. The bodies are those of `styles/`.

**A, manual clones:**

```luau
wear = function(data: Inventory, targets: Targets): Inventory
    local items = table.clone(data.items)
    local item = table.clone(items[targets.tool])
    item.durability = (item.durability or 0) - 1
    items[targets.tool] = item
    local new = table.clone(data)
    new.items = items
    return new
end,

addEnchantment = function(data: Inventory, targets: Targets): Inventory
    local items = table.clone(data.items)
    local item = table.clone(items[targets.equipment])
    local enchantments = table.clone(item.enchantments)
    table.insert(enchantments, { name = "mending", level = 1 })
    item.enchantments = enchantments
    items[targets.equipment] = item
    local new = table.clone(data)
    new.items = items
    return new
end,

move = function(data: Inventory, targets: Targets): Inventory
    local items = table.clone(data.items)
    items[targets.tool], items[targets.other] = items[targets.other], items[targets.tool]
    local new = table.clone(data)
    new.items = items
    return new
end,
```

**B, a private deep copy changed in place** (the run returns nothing; in the library it would
return `data`):

```luau
wear = function(data: Inventory, targets: Targets)
    local item = data.items[targets.tool]
    item.durability = (item.durability or 0) - 1
end,

addEnchantment = function(data: Inventory, targets: Targets)
    table.insert(data.items[targets.equipment].enchantments, { name = "mending", level = 1 })
end,

move = function(data: Inventory, targets: Targets)
    local items = data.items
    items[targets.tool], items[targets.other] = items[targets.other], items[targets.tool]
end,
```

**C, a draft:** `wear` and `move` are B's, word for word. `addEnchantment` must not call
`table.insert` (it raises on the frozen proxy), so it calls the draft's own:

```luau
addEnchantment = function(data: Inventory, targets: Targets)
    insert(data.items[targets.equipment].enchantments, { name = "mending", level = 1 })
end,
```

And `split`, which in A and B writes `local piece = table.clone(item)`, must build the new stack
field by field in C: `table.clone` of a draft copies the proxy, not the item (section 9).

A costs three to seven lines of clones per operation and one rule (clone every table on the path
before writing). B costs nothing. C costs B's comfort plus a list of functions that must not be
used on a draft, some of which fail silently.

## 8. Types under both solvers

Every file of `bench/immutability/` analyses clean in strict mode under the old solver and under
`LuauSolverV2` (luau-lsp 1.69.0), with no type function and no `read` modifier.

- **No option lets the type checker refuse a write.** Read-only properties need `read` modifiers,
  which only the new solver understands and which the library may not use. A frozen value and a
  draft are both typed `T`, writable. Protection is at run time in every option.
- **A** needs no cast: `table.clone<T>(T): T` keeps the type in both solvers.
- **B** needs one cast in the library (`deepCopy(old) :: T`) and none in game code.
- **C** types the draft as `T`, so game code reads and writes it with its own types; the library
  needs a cast to hand a proxy out as a `T`. The draft's `insert<V>({ V }, V)` and
  `remove<V>({ V }, number): V?` type cleanly in both solvers. Nothing types `pairs(draft)` or
  `table.insert(draft.list, x)` as wrong: both pass the checker.
- Two solver quirks met on the way, to know about: the new solver rejects a one-variable
  `for _ in ipairs(t)` with "Argument count mismatch. Function expects 2 arguments, but 2 are
  specified" (`for _, _ in ipairs(t)` passes); the old solver will not narrow a `Table | false`
  field used as "absent", so the draft's state keeps every field set. Separately, the existing
  conformance cases on `main` already raise new-solver errors (`GetAsync` results typed
  `unknown`); this study did not touch them.

## 9. A draft in Luau: what raises and what stays silent

Luau's `table` library and its raw functions skip metamethods. Checked on Lune by the conformance
case `luauTableSemantics` (it runs with the suite, `lune run spec -- bench/conformance`) and by
`draft/produce.spec.luau`; confirmed in Luau's source (`VM/src/ltablib.cpp`, `lbaselib.cpp`,
`lvmexecute.cpp`, luau-lang/luau, MIT).

**A proxy and freezing.** A draft has no content of its own, so a write to it calls `__newindex`.
If the proxy is not frozen, `table.insert` and `rawset` write into it raw, bypassing the draft: the
change is lost when the draft is finished. **Freezing the proxy** turns those raw writes into
errors and keeps `__newindex` working: on a frozen table, Luau calls `__newindex` for a key the
table does not hold, and raises "attempt to modify a readonly table" only for a key it holds, for
`rawset`, `table.insert`, `table.sort`, `table.clear`. One trap: Luau refuses to freeze a table
whose metatable is locked (`__metatable`), and `setmetatable` refuses a frozen table, so a draft
cannot be both frozen and have a locked metatable. The study freezes, and catches `table.clone` of
a draft another way (the clone carries the draft's state, which knows its own proxy).

| On a draft | Behaviour | In the study's draft |
|---|---|---|
| `draft.x = v`, `draft.x` | `__newindex`, `__index` | the draft's copy-on-write |
| `for k, v in draft` | `__iter` | iterates the draft, nested tables as drafts |
| `#draft` | `__len` | the right length |
| `rawset`, `table.insert`, `table.sort`, `table.clear` | raise (the proxy is frozen) | use the draft's `insert` and `remove` |
| `table.remove(draft.list)` | **silent**: reads the raw length, 0, removes nothing, returns nil | use the draft's `remove` |
| `pairs(draft)`, `next(draft)` | raw: see only the proxy's own content | the proxy's only raw key holds the state, behind a metatable that raises on any other field: a `pairs` loop that reads a value raises. `next(draft) == nil` is always false, so an emptiness test is **silently wrong** |
| `ipairs(draft)`, `table.find`, `table.concat`, `table.unpack`, `rawget`, `rawlen` | **silent**: see an empty table | nothing a library can do |
| `table.clone(draft)` | copies the proxy and its metatable, unfrozen | the clone raises at its first use |
| a draft kept after the run | (Immut: keeps working, sharing its copy) | revoked: raises |
| change the draft and return a new value | | raises |

**What remains to verify on the real engine.** The conformance case runs on Lune only so far. It
is registered in the suite (`conformanceCases.luau`), uses no data store, and would run on a Roblox
server with the next run of the conformance workflow, which talks to Roblox and so was not started
from this branch: `gh workflow run conformance --ref study/immutability` runs it. The facts it
checks are those of Luau's own source, which Roblox runs, so a difference is not expected; the
case is there so that one would be seen.

## 10. Prior art

All read in their source or their own documentation; none of their code is in this repository.

- **Immer** (immerjs/immer, MIT). Drafts are revocable proxies, revoked at the end of `produce`;
  "an immer producer returned a new value *and* modified its draft" is an error; results are deep
  frozen by default, in production too, since version 8 (2020); unchanged parts are shared, and a
  produce that changes nothing returns the base itself. Its own benchmark finds a proxy draft about
  two to three times slower than a handwritten reducer, and warns that reading drafts everything
  read (iterating 1 000 elements makes 1 000 proxies). The study's draft follows these rules.
- **Immut** (SolarHorizon/immut, MIT, 0.4.4): Immer for Luau. Drafts with `__index`, `__newindex`,
  `__len`, `__iter`; reading a nested table clones its parent (as here); draft-safe `insert`,
  `remove`, `sort`, `clear`, `find`, `concat` in `Immut.table`, because "functions from Luau's
  built-in table library do not respect metatables". No replacement for `pairs`, `next`, `ipairs`;
  results not frozen; drafts not revoked; internal keys are plain strings (`"_base"`, `"_clone"`).
  (Often attributed to littensy; Reflex's documentation links to it.)
- **Reflex** (littensy/reflex, MIT): change detection by reference (`state == stateSinceLastFlush`);
  no freezing; "state must be immutable... otherwise, the producer won't be able to detect state
  changes"; its examples clone along the path by hand, and point to Sift and Immut.
- **Charm** (littensy/charm, MIT): change detection by reference, with an optional `equals`;
  deep-freezes every new value **in Studio only**; its `deepFreeze` stops at a table already frozen,
  the shortcut `src/libraries/deepFreeze.luau` also takes.
- **Sift** (csqrl/sift, MIT): immutable helpers that always return a new table, even when nothing
  changes, and a `mergeDeep` that deep-copies nested tables, so identity of untouched parts is
  lost; never freezes in place.
- **DataForge** (PepeElToro41/dataforge, MIT): "transforms return new values instead of mutating
  the old one. Data is deep-frozen"; `deep_freeze` stops at a frozen table; every new value and
  every transaction patch is deep-frozen, in production too. Its source treats any non-nil return
  as a change, though its documentation speaks of a reference comparison.
- **uright** (Kampfkarren): no public code. His blog (Kampfkarren/blog, 0BSD): "everything in uright
  must be treated immutably", commits are pure and run a second time inside `UpdateAsync`; in
  "Thoughts and Regrets on DataStore2", DataStore2's deep copy on every `:Get()` is a regret, and
  the plan is to "expect the user to perform updates immutably" with an option "to error when they
  do this"; in "Some functions, mostly immutable ones", unchanged inputs are returned as the same
  value so that `==` checks pass.
- **Sleitnick, "Luau & Immutability"** (Medium). Could not be read in full (the page refused the
  fetch); the claims usually quoted from it (freezing is shallow, a clone of a frozen table is not
  frozen, freezing a frozen table raises) are checked directly by `luauTableSemantics`.

## 11. Recommendation

*It rests on the measures in Lune (sections 5.1 to 5.4) and on the same measures on Roblox
servers, as they are and with `--!native` (section 5.5), which confirm every ranking.*

**Freeze every value in production too, and choose the writing mode per slice: a private deep
copy (B-origin) by default, manual clones (A) for big slices. No draft.**

### 11.1 What it is

1. **Deep-freeze every value handed out, in production as in Studio.** It is A's protection, and it
   is the one change worth making whatever else is decided. It costs about 55 to 100 µs per
   operation on
   the 2 000-item inventory (A against A-nofreeze in 5.2), and 1.3 ms once at load. It turns
   the silent failures of section 6 into an error that changes nothing, which is what the
   guarantees of section 2 need (exits of value, the save snapshot, the abort of a transaction). It
   also covers a game system that writes into a value it read, which no writing mode covers. Immer
   and DataForge freeze in production; Charm and the library today, in Studio only.
2. **`writes = "copy"` by default.** `run` gets a private deep copy and may change it in place, then
   returns it (or any new value; nil still refuses). The library restores sharing by origin against
   the old value, then freezes what is new. Writing an operation needs no rule at all. On coins
   and on 50 quests it costs 0.3 µs and about 60 µs (2.6 µs with clones); sharing is kept even
   across moves and removals, so
   observers and React see only what changed.
3. **`writes = "clone"` for a big slice:** today's contract, `run` gets the frozen value itself and
   clones along its path. A forgotten clone raises (point 1). In Studio the library measures each
   copy-mode slice at load and warns when a slice holds more than about 1 000 tables, naming the
   slice and the mode to switch to: the default cannot silently become slow as a game's
   inventories grow.
4. **A per-operation override,** for the rare operation that wants the other mode: a
   once-a-session reorganisation of a big inventory can take a copy.

The declaration, with singleton string types that both solvers accept:

```luau
return playerData.slice({
    key = "inventory",
    default = { items = {}, nextId = 1 } :: Inventory,
    -- "copy" (the default): run gets a private deep copy it may change in place.
    -- "clone": run gets the frozen value and returns a new one, cloning along the path it changes.
    writes = "clone",
})

playerData.operation({
    name = "Inventory.sortAll",
    slice = InventorySlice,
    writes = "copy", -- rare and whole-slice: comfort over the copy's cost
    run = function(data: Inventory, order: string): (Inventory?, nil)
        table.sort(data.items, compareBy(order))
        return data, nil
    end,
})
```

`SliceDefinition<T>` and `OperationDefinition<T, A, R>` gain `writes: ("copy" | "clone")?`; `run`
keeps its type in both modes.

### 11.2 Why

- **Copy for small and medium slices** is where comfort is nearly free: about 60 µs on 50 quests
  (2.6 µs with clones), and no list of
  functions to avoid. B-origin, not positional B: positional comparison loses sharing for every
  item a removal shifts (4 224 new tables kept after one removal, against 2 for A).
- **Clone for big slices** because a copy of 12 349 tables costs 3.9 to 9.5 ms per operation, a
  noticeable part of a 16.7 ms frame, and throws the whole slice away as garbage each time; A
  costs 67 to 110 µs, freeze included.
- **No draft.** Its cost is acceptable for one-item edits (0.8 to 2.4 times A) but not for an
  operation that reads every item (2.1 ms for the repair of every tool, against 0.42 ms for A:
  one draft per item read, as Immer warns). And its traps are the deciding reason: `ipairs`,
  `next`, `table.find`, `table.concat`, `table.unpack` and `table.remove` stay silently wrong on a
  draft, and no library can fix them, since they skip metamethods by design. These are exactly the
  functions a developer writing "plain Luau", which is what a draft promises, reaches for. A
  forgotten clone in A raises; a forgotten `insert(...)` in C may not.

### 11.3 Separate findings, whatever the choice

- **The totals cost more than the operation.** A full pass of the totals on the old and the new
  inventory (what `runOperation` does) costs 178 µs, more than A's whole operation. A cache
  per item table brings it to 27 µs. It is sound only with immutable values and kept
  identity, which every recommended mode gives.
- **A positional identity diff of an array sees every shifted item as changed** (1 000 items after
  removing the 1 000th), even with perfect sharing. Observers of a list should diff by item id.

### 11.4 Where this is wrong

- **If most of a game's value lives in one big slice,** the default helps only the small slices,
  where A is short anyway, and the developer writes A where it matters. The mix then buys little
  over "A everywhere, frozen everywhere".
- **If an operation in copy mode runs many times per frame** (a per-tick progress on a medium
  slice), about 60 µs a time on 50 quests adds up: that slice wants clone mode, and the Studio
  warning does not
  see it, since it looks at size, not frequency.
- **If a game makes thousands of operations per second on a big slice,** the production freeze
  (about 55 to 100 µs each) is felt. It is still less than the totals' full pass.
- **On a Roblox server,** with or without native code generation, the numbers are within 10 to
  30 % of Lune's and keep their order (section 5.5).

### 11.5 What would change it

- **Luau's `pairs`, `next` and table library honouring metamethods** (`__iter`, `__len`,
  `__index`) would remove C's silent traps; a draft would then be the better default for every
  size, since it keeps sharing by construction at about 0.8 to 2.4 times the cost of A.
- **Read-only types available in both solvers** (`read` properties, once the old solver is gone)
  would catch in-place writes at analysis time in A, and shrink the case for copy mode to comfort
  alone.
- **A measure on a real server showing a deep copy of 12 000 tables well under a millisecond**
  would make copy the right mode for every slice, and drop clone mode.
- **If no game of the owner has a slice above a few hundred tables,** copy mode alone, without the
  clone mode and its warning, is simpler and enough.
