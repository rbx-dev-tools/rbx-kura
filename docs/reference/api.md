# API reference

Every call a game makes, grouped by the object it holds, in the order a game meets them: the library (`Kura`), the store it creates, the slice handles the store gives back, a player handle, then results, signals, modules and testing. Each entry opens with an example. The [cheat sheet](../cheat-sheet.md) has the most used calls on one page; the [getting started](../getting-started.md) page builds a game with them. This is the API of version {{ kura.version }}.

How to read the entries:

- `store` is what `Kura.createStore` answers, `coins` a slice handle, `earn` and `spend` operations of that slice, `userId` a player's `UserId`.
- An `id` is the id of a record. For a player it is just their `UserId`: one player, one record.
- A call that yields ends with `Async`, as in Roblox, and no other call yields.
- A call that can be refused answers `{ ok = true, value }` or `{ ok = false, reason, detail? }`: see [Results](#results-and-reasons). What each reason means is in [Reasons](reasons.md).

## Every call at a glance

| Call | Yields | What it is for |
|---|---|---|
| [`Kura.createStore(config)`](#kuracreatestore) | no | Create the store, once per game |
| [`Kura.bindPlayers(store, messages?)`](#kurabindplayers) | no | Load players on join, save them on leave |
| [`store.slice(definition)`](#storeslice) | no | Declare a part of every player's data |
| [`coins.operation(definition)`](#sliceoperation), [`coins.action(definition)`](#sliceaction) | no | Declare a named change |
| [`store.retiredSlice(definition)`](#storeretiredslice) | no | Keep a removed slice readable by a migration |
| [`store.schema()`](#storeschema) | no | The newest format of each slice |
| [`store.loadAsync(id)`](#storeloadasync) | yes | Load and hold a record |
| [`store.waitForLoadAsync(id, maxSeconds?)`](#storewaitforloadasync) | yes | Wait until a record is held |
| [`store.read(id, slice)`](#storeread) | no | Read a slice now |
| [`store.apply(id, operation, args)`](#storeapply) | no | Run an operation |
| [`store.applyAll(steps)`](#storeapplyall), [`store.step(...)`](#storeapplyall), [`store.edit(...)`](#storeapplyall) | no | Several changes, all or nothing |
| [`store.forPlayer(player)`](#storeforplayer) | no | The same calls, bound to one player |
| [`store.saveAsync(id)`](#storesaveasync) | yes | Save now |
| [`store.releaseAsync(session, reason?)`](#storereleaseasync) | yes | Save and let go of a record |
| [`store.viewAsync(id)`](#storeviewasync) | yes | Read a player who is not on this server |
| [`store.teleportAsync(id, send)`](#storeteleportasync) | yes | Save, release, then teleport |
| [`store.sessionOf(id)`](#storesessionof), [`store.state(id)`](#storestate) | no | Whether and how a record is held here |
| [`store.info(id)`](#storeinfo), [`store.saveInfo(id)`](#storesaveinfo) | no | First visit, time away; the last save |
| [`store.canMoveValue(id)`](#storecanmovevalue) | no | Whether value can leave the record now |
| [`store.closing()`](#storeclosing), [`store.health()`](#storehealth), [`store.storage()`](#storestorage) | no | The state of the server and of the data stores |
| [`store.nameOf(id)`](#storenameof), [`store.setDebug(on, ids?)`](#storesetdebug) | no | The key of a record; the debug log |
| [`store.observe(bind)`](#storeobserve) | no | Run code for each held record |
| [`store.allow(hook)`](#storeallow) | no | A rule asked before each change |
| [`store.beforeSave(hook)`](#storebeforesave) | no | Run code before each save |
| [`store.signals`](#storesignals) | | The events of the store |
| [`store.resetAsync(id)`](#storeresetasync), [`store.eraseAsync(id)`](#storeeraseasync) | yes | Reset or erase a player |
| [`store.readQuarantineAsync(id)`](#storereadquarantineasync), [`store.repairCorruptAsync(id, record)`](#storerepaircorruptasync) | yes | Repair a corrupt record |
| [`store.exportAsync(userId)`](#storeexportasync) | yes | Export a player's data |
| [`store.listVersionsAsync(id)`](#storelistversionsasync), [`store.restoreAsync(id, atMs)`](#storerestoreasync) | yes | Restore a player to an earlier version |
| [`coins.update(id, edit)`](#sliceupdate) | no | A plain change of one slice |
| [`coins.changed(listener)`](#slicechanged), [`coins.observe(watch)`](#sliceobserve) | no | Follow the changes of a slice |
| [`coins.allow(hook)`](#sliceallow), [`coins.beforeSave(collect)`](#slicebeforesave) | no | A rule, or a value handed over at each save, for one slice |
| [`me.read(slice)`](#playerread), [`me.apply(operation, args)`](#playerapply), [`me.applyAll(steps)`](#playerapplyall) | no | The calls of a player handle |
| [`me.waitForLoadAsync(maxSeconds?)`](#playerwaitforloadasync) | yes | Wait until this player is loaded |
| [`Kura.serializers`](#kuraserializers), [`Kura.perItem(items, count)`](#kuraperitem), [`Kura.containsBuffer(value)`](#kuracontainsbuffer) | no | Helpers for a slice definition |
| [`Kura.erasurePatterns(storeNames)`](#kuraerasurepatterns) | no | The templates of Roblox's automatic erasure |

The modules have their own calls, under [Modules](#modules); the entry for specs is under [Testing](#testing).

## Kura

The library itself, `local Kura = require(ServerStorage.Packages.Kura)`.

### `Kura.createStore`

```lua
Kura.createStore(config: Kura.Config): Kura.Store
```

Creates the store: the registry of your data, the sessions of this server and its modules. A game makes one, in one server Script.

<!-- example: reference/apiKura.createStore -->
```luau
local store = Kura.createStore({ storeName = "mygame" }) -- one per game, in a server Script
```

- `storeName` is the name of the data store the records live in. The options (`maxBytes`, `storage`, `renewSeconds`...) are listed in [Options](options.md).
- An unknown name in the config raises, with the names that exist, so a typo never keeps a default silently.
- On Roblox the store finds the engine itself. In a Lune spec, pass the services of a memory world (see [Testing](#testing)).

### `Kura.bindPlayers`

```lua
Kura.bindPlayers(store: Kura.Store, messages: { loadFailed: string?, sessionLost: string? }?)
```

Loads each player who joins, saves and releases them when they leave, and kicks a player whose load failed or whose session was lost, with your message (a default text when absent).

<!-- example: reference/apiKura.bindPlayers -->
```luau
Kura.bindPlayers(store, { -- load on join, save and release on leave
    loadFailed = "Your data could not be loaded. Please rejoin.", -- the kick messages
    sessionLost = "You joined another server.",
})
```

Call it once, after declaring every slice and turning on every module. A game that loads players its own way uses [`loadAsync`](#storeloadasync) and [`releaseAsync`](#storereleaseasync) instead. [Sessions](../concepts/sessions.md).

### `Kura.serializers`

```lua
Kura.serializers.record(default, fields)   Kura.serializers.array(item)
Kura.serializers.map(item)                 Kura.serializers.bytes
```

The building blocks of the `serializer` of a slice, for data plain JSON cannot hold: a record of fields, a list, a map, and `bytes` for binary data kept in a string.

<!-- example: reference/apiKura.serializers -->
```luau
local DEFAULT_PLOT = { name = "My plot", thumbnail = "" } -- `thumbnail`: any bytes
local plot = store.slice({
    key = "plot",
    default = DEFAULT_PLOT,
    serializer = Kura.serializers.record(DEFAULT_PLOT, { thumbnail = Kura.serializers.bytes }),
})
```

A game keeps its Roblox types (Vector3, CFrame...) with serializers of its own: [Saving Roblox types](../guides/roblox-serializers.md).

### `Kura.perItem`

```lua
Kura.perItem(items: (data: T) -> { [K]: I }, count: (item: I) -> number): (data: T) -> number
```

An amount summed over the items of a list, for the `valuables` of a slice. Each frozen item remembers what it adds, so a big inventory is counted only for the items that changed.

<!-- example: reference/apiKura.perItem -->
```luau
local bag = store.slice<<Bag>>({
    key = "bag",
    default = { items = {} },
    valuables = { -- each frozen item keeps what it adds: a save counts only new items
        materials = Kura.perItem(function(data: Bag)
            return data.items
        end, function(item: Item)
            return item.count
        end),
    },
})
```

Use it for lists of thousands of items: on 2,000 items it takes 36 µs where a plain function takes 235 µs.

### `Kura.containsBuffer`

```lua
Kura.containsBuffer(value: unknown): boolean
```

Whether a value holds a buffer anywhere, for a slice whose `validate` keeps buffers out.

<!-- example: reference/apiKura.containsBuffer -->
```luau
local notes = store.slice({
    key = "notes",
    default = { text = "" },
    validate = function(value)
        return not Kura.containsBuffer(value) -- no buffer in this slice, at any depth
    end,
})
```

### `Kura.erasurePatterns`

```lua
Kura.erasurePatterns(storeNames: { string }): { { store: string, key: string } }
```

The key templates to declare once for Roblox's automatic erasure of a player's data (the right to be forgotten), from every store name your game used in a live place.

<!-- example: reference/apiKura.erasurePatterns -->
```luau
for _, template in Kura.erasurePatterns({ "mygame" }) do
    print(template.store, template.key) -- mygame u{UserId}: declare it once in the Creator Hub
end
```

Raises past the 100 templates an experience may declare. For what a template cannot reach, use [`eraseAsync`](#storeeraseasync): [Reset or erase a player](../guides/support-tools.md#reset-or-erase-a-player).

## The store: declaring your data

Declare everything when the server starts, before the first player is loaded.

### `store.slice`

```lua
store.slice<<T>>(definition: Kura.SliceDefinition<T>): Kura.Slice<T>
```

Declares one part of every player's data and returns its handle, typed by `T`.

<!-- example: reference/apiDeclare.slice -->
```luau
local coins = store.slice<<Coins>>({
    key = "coins", -- its name in the saved data: never renamed
    default = { balance = 0 }, -- what a new player starts with
    valuables = {
        coins = function(data) -- what a player can buy, trade or lose
            return data.balance
        end,
    },
})
```

The fields of a definition (`key` and `default` are required):

| Field | What it is |
|---|---|
| `key` | The name of the slice in the saved data. A rename is a [migration](../guides/migrations.md#retiring-or-renaming-a-slice). |
| `default` | What a new player starts with. A field added later is filled in at the next load ([Adding a field](../guides/migrations.md#adding-a-field)). |
| `valuables` | What a player can buy, trade or lose, by name: an amount (a number) or a set of unique item ids. Only an operation can lower them ([Declare what has value](../getting-started.md#declare-what-has-value)). |
| `validate` | Checks a value before it is kept; derived from the default when absent. |
| `reconcile` | `true` also fills fields added inside nested tables ([`reconcile`](../guides/migrations.md#a-field-inside-a-nested-table-reconcile)). |
| `migrations` | The steps that change the shape of the slice over time, an append-only list ([Migrations](../guides/migrations.md)). |
| `serializer` | How the slice is stored when plain JSON is not enough ([Saving Roblox types](../guides/roblox-serializers.md)). |
| options | The [options](options.md) a slice may set: `writes`, `maxBytes`, `freezeValues`... |

Write `store.slice<<T>>(...)` for a slice with `valuables`, so its functions are typed under both type solvers. [Slices and operations](../concepts/operations.md).

#### A migration step

`migrations` is a list: the position of a step is its version, and a load runs the steps a record has not run yet, all or none. Never edit, remove or reorder a published step; add one at the end. A step has one of two shapes:

| Shape | Fields |
|---|---|
| A change of this slice | `{ label?, up, validate?, down? }`: `up(old)` returns the new value from the old one. `down` is the way back, for a [two-step rollout](../guides/deploying-a-format-change.md). |
| A move from other slices | `{ label?, reads, move, validate?, totals?, loses? }`: `move(old, sources)` builds this slice from the slices named in `reads` ([Moving data between slices](../guides/migrations.md#moving-data-between-slices)). |

Annotate what a step reads with your old type, `up = function(old: InventoryV1)`, and declare a list whose steps take different types as `local steps: { Kura.Migration } = { ... }`.

### `slice.operation`

```lua
coins.operation(definition: { name: string, run: (data: T, args: A) -> (T?, R), writes: ("copy" | "clone")? }): Kura.Operation<A, R, T>
```

Declares a named change of the slice. `run` gets the data and the arguments, and returns the new value and what [`apply`](#storeapply) answers; returning `nil` refuses the change.

<!-- example: reference/apiDeclare.operation -->
```luau
local earn = coins.operation({
    name = "Coins.earn", -- unique in the game
    run = function(data, amount: number)
        data.balance += amount
        return data, nil -- the new value, and what `apply` answers
    end,
})
```

`run` must be pure: no yield, no read of anything outside its arguments. The value it returns is checked, then kept. [An operation: a named change](../concepts/operations.md#an-operation-a-named-change), [When an operation says no](../concepts/operations.md#when-an-operation-says-no).

### `slice.action`

```lua
coins.action(definition: { name: string, run: (data: T) -> (T?, R), writes: ("copy" | "clone")? }): Kura.Operation<nil, R, T>
```

An operation with no arguments.

<!-- example: reference/apiDeclare.action -->
```luau
local claimDaily = coins.action({ -- applied as store.apply(userId, claimDaily)
    name = "Coins.claimDaily",
    run = function(data)
        data.balance += 100
        return data, nil
    end,
})
```

[Operations with no arguments](../concepts/operations.md#operations-with-no-arguments).

### `store.retiredSlice`

```lua
store.retiredSlice(definition: { key: string, serializer: Kura.Serializer<any>?, migrations: { Kura.Migration }? })
```

Declares a slice your game no longer has, so a migration of another slice can still read its data (with the label `"retired"`). It has no handle.

<!-- example: reference/apiDeclare.retiredSlice -->
```luau
store.retiredSlice({ key = "oldInventory" }) -- a move can still read it; the next save drops it
```

Once its data is gone, an older build refuses that player with `NewerData`. [Retiring or renaming a slice](../guides/migrations.md#retiring-or-renaming-a-slice).

### `store.schema`

```lua
store.schema(): { [string]: { serializer: number, version: number, switch: string } }
```

The newest format of every slice: its serializer version, its migration version, and the name your `rolloutSwitch` answers for once every server runs the build.

<!-- example: reference/apiDeclare.schema -->
```luau
local schema = store.schema() -- coins = { serializer = 0, version = 0, switch = "schema.coins.serializer0.v0" }
```

Only for a [format change rolled out in two steps](../guides/deploying-a-format-change.md).

## The store: players and their data

### `store.loadAsync`

```lua
store.loadAsync(id: Kura.Id, cancelled: (() -> boolean)?, mode: Kura.LoadMode?): Kura.ResultOf<Kura.Session, Kura.LoadReason>
```

Loads a record and holds it for this server: its session. [`bindPlayers`](#kurabindplayers) calls it for each player who joins.

<!-- example: reference/apiUse.loadAsync -->
```luau
local loaded = store.loadAsync(userId) -- what bindPlayers does when a player joins
if not loaded.ok then
    print("not loaded:", loaded.reason) -- "Held", "NewerData", "Corrupt"...
end
```

- Yields: while another server holds the record, it asks that server to save and let go, and waits.
- `cancelled` is asked while it waits: true gives up (a player who left).
- `mode = "quiet"` is a tool's load: it never asks a live holder, and answers `Held` instead.
- [Sessions](../concepts/sessions.md), [the reasons of a load](reasons.md#a-load).

### `store.waitForLoadAsync`

```lua
store.waitForLoadAsync(id: Kura.Id, maxSeconds: number?): Kura.ResultOf<Kura.Session, Kura.WaitReason>
```

Waits until this server holds the record, for code that runs before the load ends (a remote the client fires on join). It starts no load.

<!-- example: reference/apiUse.waitForLoadAsync -->
```luau
local waited = store.waitForLoadAsync(userId, 30) -- yields until loaded, 30 seconds at most
if waited.ok then
    print("ready:", waited.value.sessionId)
end
```

Answers at once when the record is held. Otherwise the reason its load was refused with, `Left` when the player left, `Timeout` after `maxSeconds`, or `Closing`. [Wait for a player to load](../guides/reading-data.md#wait-for-a-player-to-load-waitforloadasync).

### `store.read`

```lua
store.read(id: Kura.Id, slice: Kura.Slice<T>): T?
```

The value of a slice in memory, frozen. Never yields.

<!-- example: reference/apiUse.read -->
```luau
local now = store.read(userId, coins) -- { balance = 0 }, or nil when not loaded here
```

`nil` when this server does not hold the record: a player who is not loaded yet, or on another server ([`viewAsync`](#storeviewasync)). [Reading data](../guides/reading-data.md).

### `store.apply`

```lua
store.apply(id: Kura.Id, operation: Kura.Operation<A, R, T>, args: A): Kura.ApplyResult<R, T>
```

Runs an operation on a held record. On success the result carries `value`, what `run` returned second, and `data`, the new value of the slice.

<!-- example: reference/apiUse.apply -->
```luau
local earned = store.apply(userId, earn, 10) -- { ok = true, data = { balance = 10 } }
```

- Never yields; the change is saved by the next save.
- Refused with `Refused` when `run` returned nil (its second value is the `detail`), `NotLoaded` when the record is not held, `NotConfirmed` when the operation lowers a valuable while [value cannot move](../concepts/moving-value.md). Every reason: [Reasons](reasons.md#a-call-on-a-record).

### `store.applyAll`

```lua
store.applyAll(steps: { Kura.Step }): Kura.StepsResult
store.step(id: Kura.Id, operation: Kura.Operation<A, R>, args: A): Kura.Step
store.edit(id: Kura.Id, slice: Kura.Slice<T>, edit: (data: T) -> T?): Kura.Step
```

Several changes of one record, all or nothing. `step` builds an operation step, `edit` a plain change of one slice.

<!-- example: reference/apiUse.applyAll -->
```luau
local both = store.applyAll({ -- all the steps, or none
    store.step(userId, earn, 5),
    store.edit(userId, settings, function(data: Settings)
        data.music = false
        return data
    end),
})
```

- On success, `value` holds the result of each step in order, and `data` the value each step's slice was left with.
- A refusal names the step in `step`: its `index`, `operation`, `slice` and `cause` (`kind` is `"refused"`, `"failed"`, `"invalid"` or `"rule"`).
- Steps of two records are refused with `SeveralRecords`: a trade between players is the [Transactions](#transactions) module. [Several slices at once](../concepts/operations.md#several-slices-at-once).

### `store.forPlayer`

```lua
store.forPlayer(player: Player): Kura.PlayerHandle
```

The calls of the store bound to one player, so the id is not repeated: see [A player handle](#a-player-handle).

<!-- example: reference/apiPlayer.forPlayer -->
```luau
local me = store.forPlayer(player) -- a Player, or any table with a numeric UserId
```

### `store.saveAsync`

```lua
store.saveAsync(id: Kura.Id): Kura.SaveOutcome
```

Saves a held record now. The library already saves on its own, at a regular interval and when the player leaves: call it after something the player must not lose (a big purchase).

<!-- example: reference/apiUse.saveAsync -->
```luau
local saved = store.saveAsync(userId) -- "Saved", "NotOwned", "Failed" or "Unknown"
```

What each outcome means: [Saves](../concepts/sessions.md#saves).

### `store.releaseAsync`

```lua
store.releaseAsync(session: Kura.Session, reason: ("Left" | "Released")?): Kura.SaveOutcome
```

Saves and lets go of a session, so another server can load the record. [`bindPlayers`](#kurabindplayers) calls it when a player leaves.

<!-- example: reference/apiUse.releaseAsync -->
```luau
local session = store.sessionOf(userId) -- nil when this server does not hold the record
if session ~= nil then
    print(store.releaseAsync(session, "Left")) -- saves, then frees the record: "Saved"
end
```

`reason` is passed on to the `beforeSave` hooks and the `released` signal: `"Released"` when omitted, `"Left"` for a player who left.

### `store.viewAsync`

```lua
store.viewAsync(id: Kura.Id): Kura.ResultOf<Kura.View, Kura.ViewReason>
```

Reads a record without loading it: one read, no session. For a profile card, a public inventory, the visit of an absent player.

<!-- example: reference/apiUse.viewAsync -->
```luau
local view = store.viewAsync(otherId) -- one read of their key, no session: a profile card
if view.ok and view.value.exists then
    local theirs = view.value.read(coins) -- frozen, what their server last saved
    print(if theirs then theirs.balance else 0)
end
```

- A view has `exists`, `held` (another server holds the record), `read(slice)` and `info`.
- Answered from memory when the record is held here; otherwise kept 30 seconds for every caller of the server.
- Refused with `Limited` when the read budget is needed by loads. Never move value on a view: it may be stale. [A player who is not on this server](../guides/reading-data.md#a-player-who-is-not-on-this-server-viewasync).

### `store.teleportAsync`

```lua
store.teleportAsync(id: Kura.Id, send: () -> (), cancelled: (() -> boolean)?): Kura.ResultOf<nil, Kura.TeleportRefusal>
```

Saves and releases the record in one write, then calls `send`, your call to `TeleportService`, only if that write landed. The next place finds the record free.

<!-- example: reference/apiUse.teleportAsync -->
```luau
local sent = store.teleportAsync(userId, function() -- called once the record is saved and free
    TeleportService:TeleportAsync(placeId, { player })
end)
if not sent.ok then
    print("stays here:", sent.reason) -- the player keeps a session on this server
end
```

When the teleport does not happen the reason says why (`SaveFailed`, `SendFailed`...) and the player keeps a session here. [Changing server](../concepts/sessions.md#changing-server), [the reasons of a teleport](reasons.md#a-teleport).

## The store: what it knows

None of these calls yields or sends a request.

### `store.sessionOf`

```lua
store.sessionOf(id: Kura.Id): Kura.Session?
```

The session this server holds for a record, or `nil`.

<!-- example: reference/apiState.sessionOf -->
```luau
local session = store.sessionOf(userId) -- nil when this server does not hold the record
```

### `store.state`

```lua
store.state(id: Kura.Id): (Kura.RecordState, Kura.LoadPhase?)
```

Where a record stands on this server, `"None"`, `"Loading"`, `"Held"`, `"Teleporting"` or `"Releasing"`, and, while it loads, what the load waits for (`"Reading"`, `"Waiting"`, `"Resolving"`).

<!-- example: reference/apiState.state -->
```luau
local state: Kura.RecordState, phase: Kura.LoadPhase? = store.state(userId) -- "Held", nil
```

Annotate the locals as above for the old type solver. [Where a player's data stands](../concepts/sessions.md#where-a-players-data-stands).

### `store.info`

```lua
store.info(id: Kura.Id): Kura.RecordInfo?
```

What this server knows of a record it holds: whether this is the player's first visit, how many sessions they had, how long they were away, when the record was created.

<!-- example: reference/apiState.info -->
```luau
local info = store.info(userId) -- nil when this server does not hold the record
if info ~= nil and info.isNew then
    print("first visit") -- also: sessions, awaySeconds, created, updated...
end
```

The fields: `isNew`, `sessions`, `created`, `updated`, `loaded`, `lastOwnerWrite`, `awaySeconds`, `format`, `versions`, `serializers`, `userIds`, `metadata`. A field the record cannot tell is `nil`, never guessed. [Time away and offline earnings](../concepts/sessions.md#time-away-and-offline-earnings).

### `store.saveInfo`

```lua
store.saveInfo(id: Kura.Id): Kura.SaveInfo?
```

The saves of a held record: `savedAt` (when the last save landed, `os.time` of this server), `outcome` (what it answered), `dirty` (a change waits for a save) and `bytes` (the stored size).

<!-- example: reference/apiState.saveInfo -->
```luau
local saves = store.saveInfo(userId) -- { savedAt, outcome, dirty, bytes }
```

`nil` when the record is not held; `savedAt`, `outcome` and `bytes` are `nil` before the first save.

### `store.canMoveValue`

```lua
store.canMoveValue(id: Kura.Id): boolean
```

Whether value can leave the record now: true while this server is sure it holds it (its last save landed).

<!-- example: reference/apiState.canMoveValue -->
```luau
if store.canMoveValue(userId) then
    print("trades open") -- false for a moment while saves fail
end
```

Gameplay gains never need it; a game reads it to grey out a trade or a gift button. `signals.canMoveValueChanged` tells each change. [When value can move](../concepts/moving-value.md).

### `store.closing`

```lua
store.closing(): boolean
```

True once the server began to shut down, for good. Loads, teleports and moves of value are refused with `Closing` from then.

<!-- example: reference/apiState.closing -->
```luau
local function startRound()
    if store.closing() then
        return -- the server is shutting down: loads and teleports are refused
    end
    print("round starts")
end
```

`signals.closing` tells the moment.

### `store.health`

```lua
store.health(): "Healthy" | "Degraded" | "Outage"
```

The health of the data stores as this server sees them over the last two minutes.

<!-- example: reference/apiState.health -->
```luau
local health = store.health() -- "Healthy", "Degraded" or "Outage"
```

`signals.healthChanged` tells each change. [Outages](../concepts/sessions.md#outages).

### `store.storage`

```lua
store.storage(): "roblox" | "memory" | "readOnly" | "probing"
```

Where the records live: Roblox's data stores, memory in Studio when Studio has no access to the API, or `"readOnly"` (read from Roblox, never written) when your config asks for it.

<!-- example: reference/apiState.storage -->
```luau
local where = store.storage() -- "roblox"; "memory" in Studio without API access
```

Never `"memory"` or `"readOnly"` on a live server. [`storage`](options.md#storage), [Where your test data lives](../guides/studio-and-testing.md#where-your-test-data-lives).

### `store.nameOf`

```lua
store.nameOf(id: Kura.Id): { store: string, key: string }
```

The data store and the key of a record, to find it in a data store editor or an Open Cloud task.

<!-- example: reference/apiState.nameOf -->
```luau
local name = store.nameOf(userId) -- { store = "mygame", key = "u1234567890" }
```

### `store.setDebug`

```lua
store.setDebug(on: boolean, ids: { Kura.Id }?)
```

Switches the `debug` events of the log on or off, live, on this server. With `ids`, only the events of those records are emitted (an event of no record is left out); without, every record's.

<!-- example: reference/apiState.setDebug -->
```luau
store.setDebug(true) -- the debug events of the protocol, live, on this server
store.setDebug(true, { userId }) -- only those of this player's record
```

Trace one player for a while: [See problems during a playtest](../guides/recipes.md#see-problems-during-a-playtest).

[`debug`](options.md#debug).

## The store: hooks and signals

Each hook returns the function that removes it. A hook never yields.

### `store.observe`

```lua
store.observe(bind: (id: Kura.Id) -> (() -> ())?): () -> ()
```

Calls `bind` for every record held, now and later; the function it returns runs when that session ends.

<!-- example: reference/apiHooks.observe -->
```luau
store.observe(function(id) -- every record held here, now and later
    print("held", id)
    return function() -- when its session ends
        print("gone", id)
    end
end)
```

To follow one slice, use [`slice.observe`](#sliceobserve).

### `store.allow`

```lua
store.allow(hook: (request: Kura.Request) -> ("Limited" | "Closed" | "Refused")?): () -> ()
```

A rule of your game: asked before every operation and plain change. A reason returned refuses the call with it.

<!-- example: reference/apiHooks.allow -->
```luau
local shopOpen = false
store.allow(function(request) -- before each operation and update of the game
    if request.operation == "Coins.spend" and not shopOpen then
        return "Closed" -- the call is refused with this reason
    end
    return nil
end)
```

`request` has `id`, `slice`, `operation`, `args` and `origin`. A credit, a purchase grant or a support order is asked with `request.mandatory = true` and applied whatever the hook says. [A rule in your game](../concepts/operations.md#a-rule-in-your-game), [Reacting to changes](../guides/reacting-to-changes.md).

### `store.beforeSave`

```lua
store.beforeSave(hook: (id: Kura.Id, last: boolean, reason: Kura.EndReason?) -> ()): () -> ()
```

Called before each save of a held record. What the hook changes (through `apply` or `update`) is in that save.

<!-- example: reference/apiHooks.beforeSave -->
```luau
store.beforeSave(function(id, last, reason) -- before each save of a held record
    if last then
        print(id, "leaves:", reason) -- the final save here: "Left", "Teleported"...
    end
end)
```

`last` is true for the save that ends the session here (a release, a teleport, the shutdown), and `reason` then says why. [The last save](../concepts/sessions.md#the-last-save).

### `store.signals`

```lua
store.signals.<name>.connect(listener): () -> ()
```

Events of the store. `connect` returns the function that disconnects; `once` listens to the next one only.

<!-- example: reference/apiHooks.signals -->
```luau
store.signals.saved.connect(function(id, outcome) -- returns the function that disconnects
    print(id, "saved:", outcome)
end)
```

Every signal is listed in [Signals](#signals).

## The store: support tools

For an admin command, a support script or a data request. They yield, and most work only on a record no server holds: kick the player first, or run them from a tool ([From an Open Cloud task](../guides/support-tools.md#from-an-open-cloud-task)). The recipes are in [Support tools](../guides/support-tools.md).

### `store.resetAsync`

```lua
store.resetAsync(id: Kura.Id): Kura.ResultOf<Kura.SaveOutcome, Kura.ResetReason>
```

Sets every slice of a record back to its default, and saves.

<!-- example: reference/apiSupport.resetAsync -->
```luau
local reset = store.resetAsync(userId) -- every slice back to its default, then saved
```

Works through the session when this server holds the record; refused with `Held` while another server holds it. Purchase ids and transfers on their way stay. [Reset or erase a player](../guides/support-tools.md#reset-or-erase-a-player).

### `store.eraseAsync`

```lua
store.eraseAsync(id: Kura.Id): Kura.ResultOf<nil, Kura.EraseReason>
```

Erases a record for good: marked as erased so no server can write it again, then removed.

<!-- example: reference/apiSupport.eraseAsync -->
```luau
local erased = store.eraseAsync(userId) -- for good: no server can write it again
```

Refused with `Held` while another server holds it, `Busy` while value is on its way. Declare [`erasurePatterns`](#kuraerasurepatterns) first: Roblox's automatic erasure is the main path. [Reset or erase a player](../guides/support-tools.md#reset-or-erase-a-player).

### `store.readQuarantineAsync`

```lua
store.readQuarantineAsync(id: Kura.Id): Kura.ResultOf<Kura.QuarantineCopy?, Kura.QuarantineReason>
```

The copy the library kept of a record a load refused as `Corrupt`, or `nil` when there is none.

<!-- example: reference/apiSupport.readQuarantineAsync -->
```luau
local copy = store.readQuarantineAsync(userId) -- what a load refused as "Corrupt"
if copy.ok and copy.value ~= nil then
    print(copy.value.detail, copy.value.raw) -- what is wrong, and the stored value
end
```

[Repair a corrupt record](../guides/support-tools.md#repair-a-corrupt-record).

### `store.repairCorruptAsync`

```lua
store.repairCorruptAsync(id: Kura.Id, record: unknown): Kura.ResultOf<nil, Kura.RepairReason>
```

Puts a record you fixed by hand in place of a corrupt one, in one write, and removes the copy.

<!-- example: reference/apiSupport.repairCorruptAsync -->
```luau
local repaired = store.repairCorruptAsync(userId, fixedRecord) -- "Invalid" unless it was corrupt
```

Refused with `Invalid` when `record` would not load, or when the key holds a record that loads: nothing good is ever overwritten. [Repair a corrupt record](../guides/support-tools.md#repair-a-corrupt-record).

### `store.exportAsync`

```lua
store.exportAsync(userId: number): Kura.ResultOf<Kura.PlayerExport, Kura.ExportReason>
```

A player's data, read only, for a data-access request: each slice in its stored form, the plain tables `HttpService:JSONEncode` takes.

<!-- example: reference/apiSupport.exportAsync -->
```luau
local exported = store.exportAsync(userId) -- for a data-access request
if exported.ok then
    local record = exported.value.record
    print(record.status, record.data) -- "found", each slice as stored
end
```

`status` is `"found"`, `"absent"` or `"refused"` (with a `reason`). Takes nothing and writes nothing. [Export a player's data](../guides/support-tools.md#export-a-players-data).

### `store.listVersionsAsync`

```lua
store.listVersionsAsync(id: Kura.Id, fromMs: number?, toMs: number?): Kura.ResultOf<{ Kura.RecordVersion }, Kura.VersionsReason>
```

The past versions of a record's key, oldest first: `{ version, createdMs, deleted }` each. Roblox keeps one per UTC hour.

<!-- example: reference/apiSupport.versions -->
```luau
local versions = store.listVersionsAsync(userId) -- oldest first, one per UTC hour
if versions.ok and #versions.value > 0 then
    local restored = store.restoreAsync(userId, versions.value[1].createdMs) -- as it was then
    print(if restored.ok then restored.value else restored.reason) -- "Saved"
end
```

`ReadFailed` in Studio without API access, whose memory stores keep no versions.

### `store.restoreAsync`

```lua
store.restoreAsync(id: Kura.Id, atMs: number, options: { notErased: boolean? }?): Kura.ResultOf<Kura.SaveOutcome, Kura.RestoreReason>
```

Puts a record back as its key held it at `atMs` (milliseconds since the Unix epoch), through the migrations of a load, and saves. The example is under [`listVersionsAsync`](#storelistversionsasync).

- Refused with `Held` while any server holds the record, this one included: release it first.
- Refused with `Erased` for an erased record, unless `options.notErased` states the player was not erased.
- Purchase ids and transfers on their way stay as they are now. [Restore a player](../guides/support-tools.md#restore-a-player).

## The slice handle

What [`store.slice`](#storeslice) returns. Its calls take a function of the slice's data, typed by the slice, so that function needs no annotation. [`operation`](#sliceoperation) and [`action`](#sliceaction) are above, with the declarations.

### `slice.update`

```lua
coins.update(id: Kura.Id, edit: (data: T) -> T?): Kura.ResultOf<T, Kura.UpdateReason>
```

A plain change of one slice, with no operation: the new value is what `edit` returns.

<!-- example: reference/apiSlice.update -->
```luau
local updated = settings.update(userId, function(data) -- a plain change, with no operation
    data.music = false
    return data
end)
```

For data with no value (settings, a tutorial step). Lowering a valuable this way is an error in Studio and tests, and reported in a live game: use an operation. Returning `nil` or the value given changes nothing. [Updates and operations](../concepts/operations.md#updates-and-operations).

### `slice.changed`

```lua
coins.changed(listener: (id: Kura.Id, new: T, old: T, operation: string?, args: unknown) -> ()): () -> ()
```

Calls `listener` at each change of the slice, with the new and the old value and the operation that made it (`nil` for an update).

<!-- example: reference/apiSlice.changed -->
```luau
coins.changed(function(id, new, old, operation) -- at each change only
    print(id, old.balance, "->", new.balance, operation) -- operation: nil for an update
end)
```

[React to a change](../guides/reading-data.md#react-to-a-change-changed).

### `slice.observe`

```lua
coins.observe(watch: (id: Kura.Id, value: T) -> ()): () -> ()
```

Calls `watch` with the value in every held record now, then with each new value, and with the value of each record loaded later: the call that keeps a display up to date.

<!-- example: reference/apiSlice.observe -->
```luau
local stop = coins.observe(function(id, data) -- each held record now, then each change
    print(id, data.balance)
end)
```

[Follow every change](../guides/reading-data.md#follow-every-change-observe).

### `slice.allow`

```lua
coins.allow(hook: (request: Kura.Request) -> ("Limited" | "Closed" | "Refused")?): () -> ()
```

[`store.allow`](#storeallow) for this slice only.

<!-- example: reference/apiSlice.allow -->
```luau
coins.allow(function(request) -- `store.allow`, for this slice only
    return if request.operation == "Coins.cheat" then "Refused" else nil
end)
```

### `slice.beforeSave`

```lua
coins.beforeSave(collect: (id: Kura.Id, data: T) -> T?): () -> ()
```

Hands the slice a value when a save takes its snapshot, for state kept outside the slice (play time, ammo on a tool). Return `nil` to keep the slice as it is.

<!-- example: reference/apiSlice.beforeSave -->
```luau
local unsaved: { [Kura.Id]: number } = {} -- play time counted outside the slice
stats.beforeSave(function(id, data) -- at each save, hand it over
    local seconds = unsaved[id]
    unsaved[id] = nil
    return if seconds then { playSeconds = data.playSeconds + seconds } else nil
end)
```

The value goes through the checks of [`update`](#sliceupdate); a refused one leaves the slice as it was, the save goes on, and `signals.beforeSaveRefused` fires.

### `slice.key`, `slice.default`

```lua
coins.key: string
coins.default: T
```

The key and the default the slice was declared with.

<!-- example: reference/apiSlice.keyDefault -->
```luau
print(coins.key, coins.default.balance) -- coins 0
```

## A player handle

What [`store.forPlayer`](#storeforplayer) returns: the calls of the store for one player's record, without the id.

### `player.userId`

```lua
me.userId: number
```

<!-- example: reference/apiPlayer.userId -->
```luau
print(me.userId) -- player.UserId
```

### `player.waitForLoadAsync`

```lua
me.waitForLoadAsync(maxSeconds: number?): Kura.ResultOf<Kura.Session, Kura.WaitReason>
```

<!-- example: reference/apiPlayer.waitForLoadAsync -->
```luau
local ready = me.waitForLoadAsync(30) -- store.waitForLoadAsync(me.userId, 30)
```

### `player.read`

```lua
me.read(slice: Kura.Slice<T>): T?
```

<!-- example: reference/apiPlayer.read -->
```luau
local mine = me.read(coins) -- store.read(me.userId, coins)
```

### `player.apply`

```lua
me.apply(operation: Kura.Operation<A, R, T>, args: A): Kura.ApplyResult<R, T>
```

<!-- example: reference/apiPlayer.apply -->
```luau
local earned = me.apply(earn, 10) -- store.apply(me.userId, earn, 10)
```

### `player.applyAll`

```lua
me.applyAll(steps: { Kura.Step }): Kura.StepsResult
me.step(operation: Kura.Operation<A, R>, args: A): Kura.Step
me.edit(slice: Kura.Slice<T>, edit: (data: T) -> T?): Kura.Step
```

<!-- example: reference/apiPlayer.applyAll -->
```luau
local both = me.applyAll({ -- all or nothing, on this player's profile
    me.step(earn, 5),
    me.edit(settings, function(data: Settings)
        data.music = false
        return data
    end),
})
```

A step built for another id is refused with `SeveralRecords`.

## Results and reasons

A call that can be refused answers a result:

```lua
{ ok = true, value = ... }                    -- done: `value` is the answer
{ ok = false, reason = "...", detail = ... }  -- refused: `reason` says why
```

<!-- example: reference/apiResults -->
```luau
local spent = store.apply(userId, spend, 50)
if spent.ok then
    print("left:", spent.data.balance)
elseif spent.reason == "Refused" then
    print("refused:", spent.detail) -- what `run` returned with nil: "NotEnough"
else
    print("not now:", spent.reason) -- "NotLoaded", "NotConfirmed"...
end
```

- Test `result.ok`, then `result.reason`: the old type solver narrows on a tag only, never on the table.
- A call of the store answers `Kura.ResultOf<R, E>`, where `E` names only the reasons that call can give (`Kura.LoadReason`, `Kura.ApplyReason`...). A module answers `Kura.Result<R>`. `Kura.Reason` is the union of every reason.
- `apply` answers `Kura.ApplyResult<R, T>`, which also carries `data`; `applyAll` answers `Kura.StepsResult`, which also carries `step` on a refusal.
- What each reason means and what a game does about it: [Reasons](reasons.md).

### Save outcomes

`saveAsync` and `releaseAsync` answer a `Kura.SaveOutcome`: `"Saved"`, `"NotOwned"` (another server holds the record now), `"Failed"` or `"Unknown"` (the write may have landed; a later save settles it). [Saves](../concepts/sessions.md#saves).

### `Kura.Pending`

```lua
pending.status(): "pending" | "done" | "failed" | "unresolved"
pending.result(): Kura.Result<R>?
pending.settled(listener: (result: Kura.Result<R>) -> ()): () -> ()
pending.awaitAsync(): Kura.Result<R>
```

What a module answers for work that ends later, without yielding: a transfer, a trade, a shared operation.

<!-- example: reference/apiModules.pending -->
```luau
sent.settled(function(result) -- once the transfer is settled; at once if it already is
    print(sent.status(), result.ok) -- "done" true
end)
```

`"failed"` when refused at once, with nothing changed; `"unresolved"` when this server can no longer tell how it ended: never give the value back then. [What a `Pending` says](../modules/transfers.md#what-a-pending-says).

## Signals

On `store.signals`, each with `connect(listener)` and `once(listener)` ([example](#storesignals)):

| Signal | Fires when | Listener gets |
|---|---|---|
| `loaded` | a record is held, after every module loaded | `id, isNew, sessions` |
| `saved` | a save ended | `id, outcome, revision` |
| `saveResolved` | an `Unknown` save was settled by a later write | `id, revision, outcome` |
| `canMoveValueChanged` | the answer of `canMoveValue` changed | `id, can` |
| `sessionLost` | another server took the record | `id` |
| `released` | a session ended | `id, how, reason` |
| `closing` | the server began to shut down (once) | nothing |
| `applied` | an operation was applied | an event: `id`, `operation`, `deltas`, `data`, `origin`... |
| `healthChanged` | the answer of `health` changed | the new health |
| `corrupt` | a load was refused as `Corrupt` | `id`, what is wrong, whether a copy was kept |
| `beforeSaveRefused` | a value of a `slice.beforeSave` was refused | `id`, the slice, the reason |
| `problem` | a problem the game must notice: see [Problems](#problems) | a `Kura.Problem` |

`released` gives how the last write ended (`Saved`, `Requested`, `NotOwned`, `Unknown`) and why the session ended: `Left`, `Released`, `Shutdown`, `Teleported`, `Requested`, `Replaced`, `Erased` or `LoadStopped`. A coin log on `applied`: [Reacting to changes](../guides/reacting-to-changes.md#a-coin-log).

## Problems

<!-- example: reference/apiHooks.problem -->
```luau
store.signals.problem.connect(function(problem) -- every problem, also printed as one line
    if problem.kind == "TradeStuck" then
        print("trade", problem.transaction, "stuck on", problem.store, problem.key)
    end
end)
```

`signals.problem` gives one `Kura.Problem` for each problem a game must notice, and Kura also prints it as one line, `[kura] <kind> <store>/<key>: <detail>`, whether a listener is connected or not. The fields: `kind` (below), `id` (the record's id), `store` and `key` (where the record lives, as [`nameOf`](#storenameof) gives them), `detail` (one sentence for a person), `transaction` (the trade's id, for a trade problem), `server` (the `JobId`) and `at` (`os.time()` on that server). `Unhealthy` is about the server: its `id` and `key` are `nil`. A trade problem comes once per record it concerns, on the server that sees it. The event is frozen; a listener never yields. Forward them with a rate limit: [See problems during a playtest](../guides/recipes.md#see-problems-during-a-playtest).

| `kind` | What happened | What to do |
|---|---|---|
| `SaveFailed` | A save failed: nothing of it landed. The changes wait in memory and Kura tries again. | Nothing for one. Only the first failure of a streak is told, for each record: the next comes after a save of it lands. Many records at once mean the data stores are down; one record again and again, that it is refused (the detail says which: a record over 4 MB is never sent). |
| `SaveUnknown` | A save got no sure answer: it may have landed. The next write finds out. | Nothing for one; `saveResolved` tells how it ended. |
| `Throttled` | A save met a throttle code: the server writes past its budget. Kura waits and tries again. | Fewer `saveAsync` calls; let the periodic saves carry changes. |
| `LoadFailed` | A load was refused for a reason a person must look at: a read that failed, `Timeout`, `NewerData`, `MigrationFailed`, `MissingField`, `UnknownKeys`, or a module that could not resolve the record. The detail names it. | The player was not served and nothing was written. Fix the build (a migration, a field), or wait out the outage. [Reasons](reasons.md). |
| `Corrupt` | A load found a value that is not a valid record. The detail says what is wrong and whether the raw value is in quarantine. | Read it with `readQuarantineAsync`, then repair or erase it: [Support tools](../guides/support-tools.md). |
| `SessionLost` | This server lost a record it held: another server took it, or a teleport that did not happen could not load it again. Changes since the last landed save are lost. | Look for long freezes or outages on that server; `bindPlayers` kicks the player. |
| `ReleaseFailed` | The save that released a record did not land for sure. Changes since the last landed save may be lost. | Look at the `SaveFailed` lines before it: an outage at the time of a leave or a shutdown. |
| `CollectRefused` | A value a `beforeSave` collector handed over was refused (it lowered a valuable, failed its check, or raised). The save went without it. | Fix the collector: the detail says why. |
| `Unhealthy` | The data stores look `Degraded` or `Outage` from this server ([`health`](#storehealth)). | Nothing to fix in the game; Kura retries. Tell players if it lasts. |
| `TradeStuck` | A committed trade cannot be applied to a record (an operation this build no longer declares, one that raises). The record stays reserved. | Publish a build that runs the operation again; the next load applies the trade. |
| `TradeUnresolved` | The outcome of a trade cannot be told yet (its decision store cannot be reached, or a write could not confirm it). The records stay reserved. | Nothing: Kura asks again, and the next load of each record resolves it. |
| `TradeUnreadable` | A pending trade, or its decision, is stored in a form this build cannot read, or belongs to another trade. It is left as it is, and the record does not load. | Publish the build that wrote it, or look at the decision key: [Trades](../modules/trades.md). |

## Modules

Each module is a package of its own, required like the core (`require(ServerStorage.Packages.Receipts)`) and turned on with `create`, before any player is loaded. Each entry links the module's page, which lists its calls. [Modules](../concepts/modules.md).

### Receipts

```lua
Receipts.create(store: Kura.Store, config: { kept: number?, retrySaves: number? }?): Receipts.Receipts
```

Developer products: the purchase id and the grant saved in one write, so a purchase is granted once.

<!-- example: reference/apiModules.receipts -->
```luau
local receipts = Receipts.create(store)
receipts.handle(1234567890, earn, function() -- product 1234567890 runs `earn` with 500
    return 500
end)
```

Then `receipts.processAsync` goes in `ProcessReceipt`. Calls: `handle`, `handleWith`, `processAsync`, `processBoundAsync`, `products`. [Receipts](../modules/receipts.md#the-calls).

### Inbox

```lua
Inbox.create(store: Kura.Store, config: Inbox.Config?): Inbox.Inbox
```

Moves value from one record to another, online or not: gifts, mail, rewards from another player. Each transfer arrives exactly once.

<!-- example: reference/apiModules.inbox -->
```luau
local inbox = Inbox.create(store)
local giftCoins = inbox.transfer({ name = "Coins.gift", debit = spend, credit = earn })
```

<!-- example: reference/apiModules.send -->
```luau
local sent = inbox.send(userId, friendId, giftCoins, 5) -- 5 coins leave now, arrive exactly once
```

Calls: `transfer`, `send`, `outgoing`, `parked`, `withdraw`. [Transfers](../modules/transfers.md#the-calls).

### Gifts

```lua
Gifts.create(store: Kura.Store, receipts: Receipts.Receipts, inbox: Inbox.Inbox): Gifts.Gifts
```

Developer products a player buys for another player: the receiver chosen before the prompt, the gift sent once through the inbox.

<!-- example: reference/apiModules.gifts -->
```luau
local gifts = Gifts.create(store, receipts, inbox) -- products bought for another player
```

Calls: `product`, `prepareAsync`, `intended`. [Gifts bought for another player](../modules/receipts.md#gifts-bought-for-another-player).

### Drops

```lua
Drops.create(store: Kura.Store, inbox: Inbox.Inbox, config: { maxItems: number? }?): Drops.Drops
```

Items a player drops on the ground and another picks up, each picked up once.

<!-- example: reference/apiModules.drops -->
```luau
local drops = Drops.create(store, inbox) -- items left on the ground, picked up once
```

Calls: `kind`, `drop`, `pickUp`, `takeBack`, `onGround`. [Dropped items](../modules/transfers.md#dropped-items).

### Orders

```lua
Orders.create(store: Kura.Store, config: Orders.Config?): Orders.Orders
```

What an admin, a support tool or a refund asks of a record held anywhere or by nobody, applied once by the server that holds it.

<!-- example: reference/apiModules.orders -->
```luau
local orders = Orders.create(store) -- on every server
```

<!-- example: reference/apiModules.order -->
```luau
local ordered = orders.applyAsync(userId, "ticket-42", earn, 100, { by = "support", note = "lost coins" })
```

Calls: `applyAsync`, `holdAsync`, `liftAsync`, `refundAsync`, `listAsync`; each yields and answers a result. [Orders](../modules/orders.md#what-the-calls-answer).

### Shared

```lua
Shared.create(store: Kura.Store, definition: Shared.Definition<T>): Shared.Shared<T>
```

A value the players of several servers write together, with no owner: a guild, its bank. Every write goes through a player's record and is applied once.

<!-- example: reference/apiModules.shared -->
```luau
local guilds = Shared.create(store, { kind = "guild", default = { members = {} } :: Guild })
```

Calls: `operation`, `withPlayer`, `applyFor`, `read`, `readAsync`, `forget`, `forgetAsync`, `eraseAsync`. [Writing](../modules/shared.md#writing), [Reading](../modules/shared.md#reading).

### Transactions

```lua
Transactions.create(store: Kura.Store, config: Transactions.Config?): Transactions.Transactions
```

Trades between records this server holds: every step or none. `config.instances` adds the other stores of the server a trade may include (worlds, chests, any number), one module and one decision store over all of them ([players and worlds](../transactions.md#players-and-worlds)).

<!-- example: reference/apiModules.transactions -->
```luau
local transactions = Transactions.create(store)
```

<!-- example: reference/apiModules.trade -->
```luau
local traded = transactions.transact({ -- both steps, or neither
    transactions.step(userId, spend, 10),
    transactions.step(friendId, earn, 10),
})
```

Calls: `step`, `transact`, `outcomeAsync`, `busy`, `listAsync`. [Trades](../modules/trades.md#the-calls).

## Testing

A second entry, for a game's own specs in Lune. It is never loaded on a server. [Test your game in Lune](../guides/studio-and-testing.md#test-your-game-in-lune).

### `Kura.loadTesting`

```lua
Kura.loadTesting(): Testing
```

<!-- example: reference/apiTesting.loadTesting -->
```luau
local Testing = Kura.loadTesting() -- in a Lune spec; the main entry never loads it
```

### `Testing.createMemoryWorld`

```lua
Testing.createMemoryWorld(): Kura.MemoryWorld
```

A simulated experience: several servers over one set of data stores and one clock, with failures on demand.

<!-- example: reference/apiTesting.createMemoryWorld -->
```luau
local world = Testing.createMemoryWorld() -- several servers over one set of stores, one clock
local store = Kura.createStore({ services = world.server("server-a"), storeName = "mygame" })
declareCoins(store)
store.loadAsync(userId)
world.failNext("UpdateAsync", store.nameOf(userId).key, "after") -- the next save lands unanswered
local outcome = store.saveAsync(userId) -- "Unknown"
```

A world gives `server(jobId)`, `players(jobId)` (players who join and leave, for `bindPlayers`), `advance(seconds)`, `failNext(op, key, when)`, `setOutage`, `stop`, `freeze`, `thaw`, `close`, `announceRestart`, `put`, `stored`, and what the servers reported: `warnings`, `failures`, `counts`, `logs`.

### `Testing.checkDeclarations`

```lua
Testing.checkDeclarations(declare: (store: Kura.Store) -> ())
```

Runs your declarations on a test store and raises on a collision, naming both declarations.

<!-- example: reference/apiTesting.checkDeclarations -->
```luau
Testing.checkDeclarations(declareCoins) -- raises on a collision, naming both declarations
```

[Check the declarations](../guides/studio-and-testing.md#check-the-declarations).

### `Testing.checkGameCode`

```lua
Testing.checkGameCode(declare: (store: Kura.Store) -> (), samples: { [string]: unknown }?)
```

Calls each function your game gives the library once (operations, hooks, listeners), then plays one visit, and raises with every function that yields or raises.

<!-- example: reference/apiTesting.checkGameCode -->
```luau
Testing.checkGameCode(declareCoins) -- raises with each function that yields or raises
```

[When game code yields](../concepts/order-of-execution.md#when-game-code-yields).

### `Testing.snapshot`, `Testing.checkMigrations`

```lua
Testing.snapshot(options: Kura.SnapshotOptions)
Testing.checkMigrations(options: Kura.CheckMigrationsOptions)
```

`snapshot` keeps the stored form of every serializer and migration version in your repository and fails when one is edited; `checkMigrations` loads every kept sample through the current build.

<!-- example: reference/apiTesting.snapshot -->
```luau
Testing.snapshot({ declare = declareCoins, folder = "snapshots", files = files, json = json, writeMissing = true })
Testing.checkMigrations({ declare = declareCoins, folder = "snapshots", files = files, json = json })
```

`files` (`read`, `write`, `list`) and `json` (`encode`, `decode`) are yours, so the entry loads nothing of Lune. [Snapshots and past records](../guides/studio-and-testing.md#snapshots-and-past-records).

## Advanced

What a game does not need. Most of it is for the modules of this repository or for tools.

### `Kura.createRobloxServices`

```lua
Kura.createRobloxServices(options: Kura.RobloxOptions?): Kura.Services
```

The services over the Roblox engine, which `createStore` builds itself. Call it only to hand over your own sinks, and pass the result as `services`.

<!-- example: reference/robloxSinks -->
```luau
local store = Kura.createStore({
    services = Kura.createRobloxServices({ log = sendToMyLogger }),
    storeName = "mygame",
})
```

`options`: `log(event)` receives the events of the log; `fail(message)` every error the library catches, with its stack; `count(name, amount)` its counters (saves, retries, refusals); `build` names the build (the place version when absent); `engine` replaces the globals of the script, for a spec with a fake engine. A sink given replaces the output for what it receives. Raises in Lune, where there is no engine.

### Other exports of `Kura`

- `Kura.internal`: the parts of the core the modules of this repository build on (the host of a store, the stored record, the naming of stores and keys, the yield check of game code, generic helpers). Outside the 1.0 promise. Where a game would reach for one, it has its own call: [`store.nameOf`](#storenameof) for the store and key of a record, [`Testing.checkGameCode`](#testingcheckgamecode) for game code that must not yield: [Internals](../internals.md#how-the-modules-of-this-library-plug-in).

### Exported types

Every type of the API is exported by the entry, `Kura.Store`, `Kura.Slice<T>`, `Kura.Operation<A, R, T>`, the results and reasons above, the records of `info`, `saveInfo`, `viewAsync` and `exportAsync`, and the types of the entry `testing`. The ports of `Kura.Services` are exported too (`DataStores`, `DataStore`, `KeyInfo`, `Tasks`, `Server`, `PlayersPort`, `BudgetPort`, `Json`, `LogEvent`...), so a game that writes its own services for its specs never requires a file under `core/`. A module's types are named through its entry: `Receipts.ReceiptInfo`, `Inbox.Transfer`, `Orders.Sender`, `Shared.Definition<T>`... The full list, with each member, is the API snapshot `bench/api/kura.api.txt` of the repository.

### Tools outside a server

- `Inbox.sweepOutboxAsync(...)` and `Transactions.sweepTransactionsAsync(...)`: what a tool runs to finish the transfers and trades a crashed server left on their way ([Transactions](../transactions.md), [Transfers](../transfers.md)).
- `tools/orders` of the repository, run in Lune over Open Cloud: `placeCloudOrderAsync(call, request, orderId)` and `refundCloudOrderAsync(call, refund)` place an order from outside the game, with the same answers as `orders.applyAsync` and `orders.refundAsync`; `lune run order` is their command line. [Placing an order from outside the game](../modules/orders.md#placing-an-order-from-outside-the-game).
