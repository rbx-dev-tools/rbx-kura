# Studio tests

The library in a real Roblox Studio playtest, with several real clients. The conformance suite, the three-server handoff and the renewals already run on live servers through Open Cloud Luau Execution ([`bench.md`](bench.md)); a Luau Execution task has no players and no shutdown of its own, so those runs cannot show what only a running game has. The Studio layer adds that: `Players.PlayerAdded` and `PlayerRemoving` with real clients, `BindToClose` when the playtest stops, a player leaving in the middle of a write, several clients joining at once, a move to another server, the development checks catching a bug of the game, and what a client can see.

Nobody tests by hand: an agent with the Studio MCP server (`multiplayer_playtest`, `eval_server_runtime`, `eval_client_runtime`, `execute_luau`) runs the plan the runner prints, call by call.

## What is in it

| Path | What it is |
|---|---|
| `studio.project.json` | The Rojo project of the test place: the library (`ServerStorage.src`), the Studio layer (`ServerStorage.bench.studio`), the entry script (`ServerScriptService.StudioTests`), the client scan (`ReplicatedStorage.StudioClient`), and `HttpService.HttpEnabled`, which a plugin cannot set. |
| `bench/studio/createTestGame.luau` | The small game: one instance of the library over the real engine port, bound with `bindPlayers`, a `coins` slice with a total (shown to every client in the leaderstats) and a `profile` slice holding a server-only secret. Every `UpdateAsync` passes through a delay the scenarios set: a slow data store on demand. |
| `bench/studio/scenarios/` | One file per scenario: its plan (the steps a runner takes) and its phases (what the server checks). |
| `bench/studio/createHarness.luau` | What the eval calls reach on the playtest server: it creates the game of a run and runs each phase in a thread of its own, keeping its verdict. |
| `bench/studio/place/` | The only files that name Roblox globals (`--!nocheck`): the engine over the real services, the entry script, the cleanup called in edit mode. |
| `bench/studio/client/scanClientView.luau` | Runs on a client: looks through everything it can see for server-only data. |
| `.lune/studio.luau` | The runner: `build`, `plan`, `sink`, `verdict`. |

Everything except `place/` is plain Luau and runs in Lune: `createHarness.spec.luau` plays every scenario on the memory world, with players a fake engine makes join and leave, exactly as the phases run in Studio.

## How to run

1. Load the ids of the test experience into `ROBLOX_CI_UNIVERSE_ID` and `ROBLOX_CI_PLACE_ID` (they live outside the repository, never in a tracked file).
2. `lune run studio -- build` builds `bench-out/studio/studio.rbxl` (Rojo on the path, or `ROJO`).
3. Start the sink and leave it running: `lune run studio -- sink`. A closing server sends its verdict there, since it is gone before anyone can ask it.
4. Open the built place in Studio (answer the "Auto Recovery" dialog if it shows). On a shared machine, Studio is a whole-machine job: take the machine's lock first, and close only the Studio you opened.
5. `lune run studio -- plan all` (or one scenario name, and `--run-id <id>` to choose the id) prints one JSON line per call: `tool`, `arguments`, `note`. Make every call in order. The first sets the universe and the place through `execute_luau`; a line with the tool `scenario` only names the next scenario; a line with the tool `lune` is a command to run (`lune run studio -- verdict ...`, which waits up to 45 s for a closing server and exits with 0 when it passed); the last call deletes what the run wrote.
6. A scenario passes when every verdict it returns has `"ok": true`. A verdict carries `detail` (why) and `facts` (what was measured). Every verdict is also printed on the server and sent to the sink, so `bench-out/studio/sink.log` keeps the whole run.

Each scenario runs in a playtest of its own, and on stores of its own: the test run of a scenario is `<run id>-<scenario>`, so the players -1, -2... of two scenarios never share a record. A run id is letters and digits, 12 at most, which keeps every store name under the 50 characters of a data store.

## Where the records go

When Studio may reach the data stores (Studio API access on for the experience), the game writes to them, in stores named `st.<kind>.studio.v1.r<run>-<scenario>`, and the cleanup removes every key of those stores (the stores stay listed, empty: only Open Cloud deletes a store). When it may not, `configure` answers `memory`: the records go to a memory world inside the playtest server (`src/testing/createMemoryWorld.luau`), and everything else stays real: the engine, the players, the threads, `BindToClose`. On 2026-12-01 Studio API access was off for the test experience (requirements, section 0), so both recorded runs used `memory`.

## The scenarios

| Scenario | Clients | What passing proves | Pass condition |
|---|---|---|---|
| `rejoin` | 2, then 2 more | `PlayerAdded` and `PlayerRemoving` with real clients load and release a record, and its data is kept for the next visit. | Both players are loaded and changed; after both clients leave, each record is released (no holder) and holds its change; the two new clients get records of their own with the Studio start value; the two old records load again with their change. |
| `slowLeave` | 1 | A player who leaves during a slow write loses nothing, and the record ends released. | Every write waits 15 s; a save is in flight when the client is removed; the save ends `Saved`, the release follows it, and the record ends released with the change. |
| `closeSaves` | 3 | Stopping a server with players in runs `BindToClose`, which saves and releases every record within its budget. | Three players changed, nothing saved, writes slowed by 1 s; after the stop, every record is released with its change within 28 s, reported by a `BindToClose` of the harness to the sink. |
| `crowd` | 4 | Four players loading at the same moment each get their own record, and none is sent away. | Four loads start together when the game is created; each player is loaded with the Studio start value, in four distinct records, with no kick and no lost session. |
| `devChecks` | 1 | The development checks forced in Studio catch a game that changes a value in place or spends with a plain update, with a stack. | `bugs/grantInPlace.luau` raises `attempt to modify a readonly table` with a stack naming that file; `bugs/spendByUpdate.luau` raises "lowers the total" with a stack naming that file; the coins are unchanged. |
| `clientView` | 2 | A client sees the data the game chooses to show and nothing server-only. | With a secret in every profile, each client finds its coins in the leaderstats, no instance name, string value or attribute holding the secret, no module of the library, and nothing in `ServerStorage` or `ServerScriptService`. |
| `teleport` | 1 | A player who moves server arrives with every change and finds the record free at once. | The departure saves and releases in one write (`Saved`); a second instance of the game on another job id, over the same storage, loads the record within 5 s with the last change. |

### Results of 2026-12-01

Two full runs, `m45a` and `m45b`, every scenario green in both, on the `memory` storage:

| Scenario | `m45a` | `m45b` |
|---|---|---|
| `rejoin` | released 10.7 s and 20.4 s after the change (the two leaves, about 10 s each) | 10.9 s and 21.3 s |
| `slowLeave` | left during the write; save `Saved`, released 30.0 s after the change | the same, 30.0 s |
| `closeSaves` | 3 records released 1.02 s into the close | 1.05 s |
| `crowd` | 4 loads at once, 4 records | the same |
| `devChecks` | both bugs caught at `grantInPlace:9` and in `spendByUpdate` | the same |
| `clientView` | no leak on either client (2,431 and 2,199 instances looked at) | 2,200 and 2,199 |
| `teleport` | departure `Saved`, arrival without waiting | the same |

`devChecks` also records the fact `freezeForcedInStudio`: false in both runs. An instance created with `freezeValues = false` is not frozen in Studio, while requirement C4 says the option must be ignored there. It does not decide the verdict; it is a gap of the core, reported in section 0 of the requirements.

## What Studio cannot test

- **A rejoin under the same user id within one playtest.** A client added after a leave gets a new id. A same-id rejoin needs a second playtest on real data stores: the next playtest gives -1, -2... again.
- **Real data stores, while Studio API access is off for the experience.** The scenarios then run on the memory storage, and nothing about the service itself (cache, throttling, real latency) is tested here; that is the conformance suite's job.
- **A real teleport.** Studio teleports only between places of one experience, and the test experience has one place. A second place is the owner's decision; until then `teleport` plays the arrival on a second instance of the game. With a second place, a scenario would call `TeleportService:TeleportAsync` after the departure and load on the arrival server.
- **Several servers.** A playtest has one server. Two servers meet only through the second instance of the game, on another job id over the same storage.
- **Crashes and moderation shutdowns.** Studio always runs `BindToClose`; a server that dies without it is the bench's and the model's job.
- **Throttling and the budgets of a full server.** Studio has at most 8 clients, and its budgets are not those of a live server.
