# Studio tests

The library in a real Roblox Studio playtest, with several real clients. The conformance suite, the three-server handoff and the renewals already run on live servers through Open Cloud Luau Execution ([`bench.md`](bench.md)); a Luau Execution task has no players and no shutdown of its own, so those runs cannot show what only a running game has. The Studio layer adds that: `Players.PlayerAdded` and `PlayerRemoving` with real clients, `BindToClose` when the playtest stops, a player leaving in the middle of a write, several clients joining at once, a move to another server, the development checks catching a bug of the game, and what a client can see.

Nobody tests by hand: an agent with the Studio MCP server (`multiplayer_playtest`, `eval_server_runtime`, `eval_client_runtime`, `execute_luau`) runs the plan the runner prints, call by call.

## What is in it

| Path | What it is |
|---|---|
| `studio.project.json` | The Rojo project of the test place: the library (`ServerStorage.src`), the Studio layer (`ServerStorage.bench.studio`), the entry script (`ServerScriptService.StudioTests`), the client scan (`ReplicatedStorage.StudioClient`), and `HttpService.HttpEnabled`, which a plugin cannot set. |
| `bench/studio/createTestGame.luau` | The small game: one instance of the library over the real engine port, bound with `bindPlayersAsync`, a `coins` slice with a valuable (shown to every client in the leaderstats) and a `profile` slice holding a server-only secret. Every `UpdateAsync` passes through a delay the scenarios set: a slow data store on demand. |
| `bench/studio/scenarios/` | One file per scenario: its plan (the steps a runner takes) and its phases (what the server checks). |
| `bench/studio/createHarness.luau` | What the eval calls reach on the playtest server: it creates the game of a run and runs each phase in a thread of its own, keeping its verdict, to which it adds the load and release times (`measureVisits.luau`) and the data store budgets. |
| `bench/studio/arriveFromTeleport.luau` | What makes a server the arrival place of `teleport`: a player who comes with a run in the teleport data (`readTeleportNote.luau`) configures the game and starts the phase `arrive` (`scenarios/teleportArrival.luau`). |
| `bench/studio/place/` | The only files that name Roblox globals (`--!nocheck`): the engine over the real services, the entry script, the cleanup called in edit mode. |
| `bench/studio/client/scanClientView.luau` | Runs on a client: looks through everything it can see for server-only data. |
| `.lune/studio.luau` | The runner: `build`, `plan`, `sink`, `verdict`. |

Everything except `place/` is plain Luau and runs in Lune: `createHarness.spec.luau` plays every scenario on the memory world, with players a fake engine makes join and leave, exactly as the phases run in Studio.

## How to run

1. Load the ids of the test experience into `ROBLOX_CI_UNIVERSE_ID` and `ROBLOX_CI_PLACE_ID` (they live outside the repository, never in a tracked file).
2. `lune run studio -- build` builds `bench-out/studio/studio.rbxl` (Rojo on the path, or `ROJO`).
3. Start the sink and leave it running: `lune run studio -- sink`. A closing server sends its verdict there, since it is gone before anyone can ask it.
4. Open the built place in Studio (answer the "Auto Recovery" dialog if it shows). On a shared machine, Studio is a whole-machine job: take the machine's lock first, and close only the Studio you opened.
5. `lune run studio -- plan all` (or one scenario name, and `--run-id <id>` to choose the id) prints one JSON line per call: `tool`, `arguments`, `note`. Make every call in order. The first sets the universe and the place through `execute_luau`; a line with the tool `scenario` only names the next scenario; a line with the tool `lune` is a command to run (`lune run studio -- verdict ...`, which waits up to 120 s for a closing or an arrival server and exits with 0 when it passed); a line with the tool `solo_playtest` starts or stops a solo playtest; the last call deletes what the run wrote.
6. A scenario passes when every verdict it returns has `"ok": true`. A verdict carries `detail` (why) and `facts` (what was measured). Every verdict is also printed on the server and sent to the sink, so `bench-out/studio/sink.log` keeps the whole run.

Each scenario runs in a playtest of its own, and on stores of its own: the test run of a scenario is `<run id>-<scenario>`, so the players -1, -2... of two scenarios never share a record. A run id is letters and digits, 12 at most, which keeps every store name under the 50 characters of a data store.


## Where the records go

When Studio may reach the data stores (Studio API access on for the experience), the game writes to them, in stores named `st-<run>-<scenario>` and `st-<run>-<scenario>.<kind>`. When it may not, `configure` answers `memory`: the records go to a memory world inside the playtest server (`src/testing/createMemoryWorld.luau`), and everything else stays real: the engine, the players, the threads, `BindToClose`. Studio API access has been on for the test experience since 2026-12-01; the runs of mission 45 used `memory`, every run since uses `real`.

The cleanup, the last call of a plan, removes every key of every store of the run (it retries while the server throttles the listing). Every removed key reads back nil at once, but `ListKeysAsync` and `ListDataStoresAsync` still named most of them and their stores about 20 minutes later (they keep their old versions for 30 days, as every `RemoveAsync` does). Only Open Cloud deletes a store for good, and the Studio runner has no key.

## The arrival place

A real teleport needs a second place in the experience, and Studio opens the **published** version of the destination. The arrival place is the same place file, built by `lune run studio -- build` and published to the second place of the test experience (publishing needs a key, so it is done from a machine that has one). Its entry script makes it the arrival by itself: the first player who comes with a run in the teleport data (`readTeleportNote`, checked field by field since it comes from the client) configures the game of that run and starts the phase `teleport/arrive` (`arriveFromTeleport.luau`), whose verdict goes to the sink. A plain join does nothing. The departure finds the arrival place with `AssetService:GetGamePlacesAsync`, so no place id is written anywhere. Republish it whenever `teleportArrival.luau`, `arriveFromTeleport.luau`, the harness or the game change.

## The scenarios

| Scenario | Clients | What passing proves | Pass condition |
|---|---|---|---|
| `rejoin` | 2, then 2 more | `PlayerAdded` and `PlayerRemoving` with real clients load and release a record, and its data is kept for the next visit. | Both players are loaded and changed; after both clients leave, each record is released (no holder) and holds its change; the two new clients get records of their own with the Studio start value; the two old records load again with their change. |
| `slowLeave` | 1 | A player who leaves during a slow write loses nothing, and the record ends released. | Every write waits 15 s; a save is in flight when the client is removed; the save ends `Saved`, the release follows it, and the record ends released with the change. |
| `closeSaves` | 3 | Stopping a server with players in runs `BindToClose`, which saves and releases every record within its budget. | Three players changed, nothing saved, writes slowed by 1 s; after the stop, every record is released with its change within 28 s, reported by a `BindToClose` of the harness to the sink. |
| `crowd` | 4 | Four players loading at the same moment each get their own record, and none is sent away. | Four loads start together when the game is created; each player is loaded with the Studio start value, in four distinct records, with no kick and no lost session. |
| `devChecks` | 1 | The development checks forced in Studio catch a game that changes a value in place or spends with a plain update, with a stack, and `freezeValues = false` does not turn the freeze off there (C4). | `bugs/grantInPlace.luau` raises `attempt to modify a readonly table` with a stack naming that file; `bugs/spendByUpdate.luau` raises "lowers the total" with a stack naming that file; the coins are unchanged; a value handed out by an instance created with `freezeValues = false` is frozen. |
| `clientView` | 2 | A client sees the data the game chooses to show and nothing server-only. | With a secret in every profile, each client finds its coins in the leaderstats, no instance name, string value or attribute holding the secret, no module of the library, and nothing in `ServerStorage` or `ServerScriptService`. |
| `teleport` | 1, solo | `teleportAsync` sends a player only once saved and released, and the arrival place loads every change at once; a teleport that fails leaves the player here with the record held. | `refused`: a teleport to a made-up place id raises, the answer is `SendFailed`, and the player is still in the server with a session whose record holds the change. `send`: the departure saves and releases (`Saved`), then sends the player to the arrival place, and reports `sent` to the sink before it goes. `arrive`, on the arrival server: the record is loaded within 5 s of the player's arrival, with the coins the departure saved, on the real data stores, then released (`Saved`). |
| `returnVisit` | 1, then 1 in a new playtest | A player who comes back in a later playtest, under the same user id, finds the data on the real data stores. | The first playtest changes the coins and stops (`BindToClose` releases); in the next playtest player -1 is loaded within 5 s with that change. Fails on the memory storage. |

`teleport` runs in a **solo** playtest (`solo_playtest`): in a local multiplayer playtest the server's `TeleportAsync` returns, then the client refuses with `Cannot Teleport in the current Studio context` and the server gets `TeleportInitFailed` (requirements, section 0). The phase `send` handles that case as a game must (design 23.1): it loads the record again here and fails with the facts `initFailed`, `reload` and `heldAgain`. In solo the send ends the playtest of the departure, and Studio runs the arrival place in its stead: the wait of the `send` eval ends with "the server peer is gone", and the runner reads `sent` and `arrive` from the sink. The solo player is the Studio account itself, with its real user id: its records live only in the stores of the run, which the cleanup empties, and no verdict printed in a document names it.

Every verdict also carries what the harness measures on its own: `loads` and `loadMaxSeconds` (from a player's join to the load of the record, the slowest), `releases` and `releaseMaxSeconds` (from a player's leave to the release), and `budgetGetAsync`, `budgetSetIncrementAsync`, `budgetUpdateAsync`, what `DataStoreService:GetRequestBudgetForRequestType` answers when the phase ends.

### Results of 2026-12-01, real data stores

Two full runs, `m47b` and `m47c`, every scenario green in both (and a first pass `m47a` of `rejoin`, green):

| Scenario | `m47b` | `m47c` |
|---|---|---|
| `rejoin` | loads 0.95 s; released 0.33 s after each leave; data back, new clients with their own records | loads 0.93 to 0.97 s; released 0.38 s after each leave |
| `slowLeave` | left during the 15 s write; save `Saved`, then released 19.6 s after the leave | the same, 19.6 s |
| `closeSaves` | 3 records released 1.57 s into the close | 1.55 s |
| `crowd` | 4 loads at once, all held 1.04 s after the start | the same, 1.04 s |
| `devChecks` | both bugs caught at `grantInPlace:9` and in `spendByUpdate`; `freezeForcedInStudio` true | the same |
| `clientView` | no leak on either client (2,199 instances each) | 2,199 and 1,967 |
| `teleport` | `refused`: `SendFailed`, reloaded in 0.98 s; `send`: saved and released in 0.40 s; `arrive`: loaded 0.77 s after the arrival, 5.38 s after the departure asked, with 14,242 coins, released in 0.32 s | `refused` 0.93 s; saved and released in 0.38 s; loaded 0.66 s after the arrival, 5.94 s after the ask, released in 0.30 s |
| `returnVisit` | the next playtest found 10,777 coins, loaded in 0.67 s | the same, 0.67 s |

The data store budgets read 586 to 617 for each request type at the end of a phase, 635 to 665 after the minute of `rejoin`, and 693 after the minute a refused teleport waited: they never came near zero.

A multiplayer try of `send` (run `m47m`) showed the `TeleportInitFailed` path for real: the server's `TeleportAsync` returned 0.43 s after the save and release (0.30 s), the client refused, `TeleportInitFailed` reached the server 1 s later, and the record loaded again with the coins (`heldAgain` true).

## What Studio cannot test

- **A rejoin under the same user id within one playtest.** A client added after a leave gets a new id. `returnVisit` does it across two playtests instead.
- **A teleport in a multiplayer playtest.** Studio refuses it on the client; only a solo playtest teleports, with one player.
- **Several servers at once.** A playtest has one server, and a solo teleport replaces it with the arrival server. Two servers that hold records at the same moment meet only through the second instance of the game (`makeArrival`), on another job id over the same storage.
- **Crashes and moderation shutdowns.** Studio always runs `BindToClose`; a server that dies without it is the bench's and the model's job.
- **Throttling and the budgets of a full server.** Studio has at most 8 clients, and its budgets are not those of a live server.
