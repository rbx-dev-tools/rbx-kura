# Order of execution

This page shows how a player's data moves through the library. Start with the short version: it needs no knowledge of the API. The sections after it show each step in detail, for when you write code that hooks into it.

## The short version

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 40}}}%%
flowchart LR
    A["A player joins"] --> B["The library loads<br/>their saved data"]
    B --> C["The data lives in memory<br/>on this server"]
    C <--> D["Your game reads and changes it:<br/>instant, no waiting"]
    C --> E["Saved on its own,<br/>about every 10 seconds"]
    C --> F["The player leaves:<br/>last save, data let go"]
```

1. When a player joins, the library reads their saved data once and keeps it in the server's memory.
2. Your game reads and changes that copy in memory. Nothing waits for the network, so a change is instant.
3. The library writes the copy back on its own: about every 10 seconds, when the player buys something, and one last time when they leave.

### Only one server at a time

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 40}}}%%
flowchart LR
    A["Server A holds<br/>the player's data"] --> B["Server B wants it:<br/>it asks A to let go,<br/>and waits"]
    B --> C["Server A saves<br/>and lets go"]
    C --> D["Server B loads<br/>the data"]
```

A player's data belongs to one server at a time. Every save checks that this server still holds it, and a server that wants the data must wait until the holder lets go. This is what stops an item from being copied: two servers can never both change the same player's data.

### What is saved: serialization

A DataStore only keeps text (JSON): numbers, strings, booleans, and tables of them. A Roblox value such as a `Vector3`, a `Color3` or a `CFrame` cannot be written as it is. A slice that holds one declares a **serializer**: the pair of functions that turns the value into a form a DataStore keeps (encode, at each save) and back (decode, at each load).

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 35}}}%%
flowchart TB
    A["In memory, what your game uses:<br/>spawn = Vector3(10, 5, 2)"] -- "save: the serializer encodes" --> B["Stored form:<br/>spawn = { x = 10, y = 5, z = 2 }"]
    B --> C["DataStore<br/>(JSON text)"]
    C -- "load: the serializer decodes" --> D["In memory again:<br/>spawn = Vector3(10, 5, 2)"]
```

The library ships the mechanism and no format of its own for Roblox types: `serializers.record`, `serializers.array` and `serializers.map` combine the serializers of the fields, and the serializers of the types themselves (`Vector2`, `Vector3`, `CFrame`, `Color3`, `UDim`, `UDim2`, `EnumItem`, `DateTime`, `NumberRange`, `BrickColor`) are code you copy into your game from [Serializers for Roblox types](../guides/roblox-serializers.md), so their stored format is yours and changes only when you change it. In a record, the fields you name go through their serializer and the others are stored as they are:

```luau
local serializers = Kura.serializers
local robloxSerializers = require(path.to.robloxSerializers) -- copied from the recipe page

local DEFAULT_HOME = { name = "Home", spawn = Vector3.zero, wallColor = Color3.new(1, 1, 1) }

local home = store.slice({
    key = "home",
    default = DEFAULT_HOME,
    serializer = serializers.record(DEFAULT_HOME, {
        spawn = robloxSerializers.vector3(Vector3.new),
        wallColor = robloxSerializers.color3(Color3.new),
    }),
})
```

| What your slice holds | What to do |
|---|---|
| numbers, strings, booleans, tables of them | nothing: no serializer needed |
| Roblox types (`Vector3`, `Color3`, `CFrame`, an `Enum` item...) | a serializer copied from [the recipe page](../guides/roblox-serializers.md), as above |
| a format of an outside serializer | one serializer entry that calls it ([the recipe page](../guides/roblox-serializers.md#an-outside-serializer)) |
| an Instance (a Part, a Tool, a Model) | never saved: save what lets you rebuild it, such as its name or an item id |

Three rules follow:

- **A value with no serializer that a DataStore cannot keep is refused** at the change that puts it there (`Invalid`), not at the save, so you see the mistake at once.
- **A serializer runs at every save and load**: it must be pure and must not yield, like a migration.
- **A stored value that does not decode refuses the load** (`Corrupt`): the player's data is never replaced by the default. [Serializers for Roblox types](../guides/roblox-serializers.md) has the stored form of each type, and [values](../values.md) the details.

**Changing how a slice is stored.** A serializer that once wrote data is never edited: the records it wrote must still decode. To store a slice another way, give `serializer` a list instead of one serializer, the old entries first and the new one last. The position of an entry is its **serializer version**, and the record keeps the version each slice was written with (`meta.serializers = { home = 2 }`; a slice with no serializer is at version 0 and is not listed). A load decodes each slice with the entry that wrote it; a save writes with the last entry. A record whose serializer version is above the list, written by a newer build, is refused with `NewerData` before anything is written. Annotate each entry `Kura.AnySerializer`: the old type solver takes the type of the first entry for a whole list written inline. The snapshot test of the testing entry keeps the stored form of each entry and fails when one is edited, removed or reordered ([Studio and testing](../guides/studio-and-testing.md#snapshots-and-past-records)).

```luau
-- 1: the spawn as a map; 2: the spawn as an array, a third of the bytes. Append only.
local asMap: Kura.AnySerializer = { serialize = encodeAsMap, deserialize = decodeMap }
local asArray: Kura.AnySerializer = { serialize = encodeAsArray, deserialize = decodeArray }

-- Named at the call: the entries are `AnySerializer`, so the default alone would not type the slice.
type Home = { name: string, spawn: Vector3, wallColor: Color3 }
local home = store.slice<<Home>>({ key = "home", default = DEFAULT_HOME, serializer = { asMap, asArray } })
```

The shape of a slice changes the same way, through its `migrations`: an append-only list of steps whose position is the slice's **migration version** (`meta.versions`). A load runs, on a copy, every step above the stored version, and saves the result at the last one; a new player starts from the default at the last version and runs none.

**Moving data between slices.** A step may be a move: `reads = { inventory = "coinsRenamed" }` and `move(old, sources)` in place of `up`, declared in the slice that receives the data. The load runs the inventory up to its step labelled `"coinsRenamed"`, then the move, then the inventory's next step, which drops what moved, then the rest of both lists: every step of every slice runs in one order computed from the declarations, the same for every record. A slice that left the game is declared with `retiredSlice({ key = "pets" })` and read with the label `"retired"`; the next save removes its data. These checks run at the first load: a source or a label that does not exist, a label on the last step of its slice, or moves that would each have to run before the other, raise in Studio and tests and refuse every load on a live server. Declare every slice before the first load.

#### Making it smaller: a table packed into a buffer

A slice that grows large (a long inventory, a list of quests) can be stored packed instead of as plain JSON. `serializers.compact` turns the slice into one `buffer` with its own compact format: each key written once, small numbers in one byte. Roblox then compresses that buffer with zstd on its own when it is shorter that way. At the next load the buffer is decoded back into the table your game uses: your code never sees the buffer.

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 35}}}%%
flowchart TB
    A["In memory: the inventory table<br/>your game reads and changes"] -- "save: serializers.compact packs it" --> B["One buffer: keys written once,<br/>small numbers in one byte"]
    B -- "Roblox compresses it (zstd)<br/>when that makes it shorter" --> C["DataStore"]
    C -- "load: decompressed, then unpacked" --> D["In memory: the same table"]
```

Measured on game-like profiles (counters, settings, quests and a list of items):

| Profile | Plain JSON | Packed and compressed | Size kept |
|---|---|---|---|
| new player, 5 items | 1 092 bytes | 704 bytes | 64 % |
| regular, 150 items | 18 231 bytes | 4 648 bytes | 25 % |
| veteran, 1 500 items | 178 462 bytes | 35 212 bytes | 20 % |

```luau
local DEFAULT_INVENTORY = { items = {} }

local inventory = store.slice({
    key = "inventory",
    default = DEFAULT_INVENTORY,
    serializer = serializers.compact(serializers.plain(DEFAULT_INVENTORY)),
})
```

Plain JSON stays the default, because any tool can read it. Turn `compact` on for a slice that is large, or that grows toward its `maxBytes` or the 4 MiB of a key: it is the first remedy for a big slice. A slice can switch to it at any time with no migration, because the decoder still reads the plain form a record saved before. For a slice of Roblox types, pack the serializer of the record instead of `serializers.plain`: `serializers.compact(homeSerializer)`.

### Words used below

| Word | Meaning |
|---|---|
| **record** | everything saved for one player, in one DataStore key |
| **slice** | one part of a record that your game declares: coins, inventory, settings |
| **session** | this server holding a player's record, from the load to the release |
| **operation** | a named change your game declares, such as "buy an item", run by `apply` |
| **release** | the last save, after which another server may load the record |
| **serializer** | how a slice's value is turned into a form a DataStore keeps, and back |

## Rules and modules

The core of the library only knows how to hold, change and save a player's data safely. You add to it in two ways, and the question that picks one is: **must something be saved together with the change?**

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 60}}}%%
flowchart LR
    R["A rule<br/>(anti-cheat, rate limit, logs)"] --> H["The hooks:<br/>allow, before a change<br/>applied, after a change"]
    M["A module<br/>(Receipts, Game passes,<br/>Transfers, Trades, Audit)"] --> P["The plug-in points:<br/>load, save, after a save,<br/>value moving, shutdown"]
    H --> C["The core:<br/>holds and saves<br/>the player's data"]
    P --> C
```

- **A rule** refuses or watches a change, and saves nothing. `allow` is asked before a change and may refuse it; `applied` hears every change after it happened. You write a rule in your game in a few lines. A rule you want in several games can be put in a folder of its own with its tests, a **plug-in**, like the package `rateLimit` (`modules/rateLimit`): that is only where the code lives, it works the same way.
- **A module** is needed when something must be saved **in the same write** as the change: the purchase id beside the coins it granted, so a crash between two writes can never grant a purchase twice. The module owns a zone of the record and the core calls it at fixed points. The official modules cover purchases, game passes, gifts and trades; a module your game never turns on costs nothing and leaves no field in the record.

| | A rule | A module |
|---|---|---|
| **Example** | a frozen account cannot offer a trade; at most 6 trades a minute | a purchase with Robux is never granted twice |
| **Can refuse a change** | yes | yes |
| **Saves data of its own** | no | yes, in the same write as the change |
| **Where the code lives** | in your game, or shared as a plug-in | beside the core, tested with it |
| **Effort** | a few lines | a component of its own |

### For the whole game, or for one slice

| When | For the whole game | For one slice |
|---|---|---|
| after a change | `store.signals.applied` | `coins.changed(function(id, new, old) ... end)` |
| before a change, to refuse it | `store.allow`, which sees every slice | `coins.allow(function(request) ... end)`, asked only about the coins |
| the shape of the data | | the `validate` of the slice |
| one gesture of the game | | the operation itself: its `run` returns nil to refuse |

A rule about one slice:

```luau
coins.allow(function(request)
    if frozenAccounts[request.id] then
        return "Closed" -- refused: the coins do not change
    end
    return nil
end)
```

It is `store.allow` with `if request.slice ~= "coins" then return nil end` written for you: the same request, the same answers, the same cleanup, so a rule moves from one to the other unchanged. Every allow hook, of the instance or of a slice, is asked in the order it was added, and the first reason refuses: the hooks after it are not asked.

### When the core calls a module

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 400, "nodeSpacing": 30, "rankSpacing": 30}}}%%
flowchart TB
    A["A player joins"] --> B["At load: the module finishes what a previous server left<br/>(delivers a gift, ends a trade)"]
    B --> C["While the player plays, a module may stop<br/>value from moving (a trade is being decided)"]
    C --> D["At each save: the module's zone is written<br/>in the same write as the data"]
    D --> E["After the save: the module answers the purchase<br/>to Roblox, or confirms a delivery"]
    E --> F["The server shuts down: the module finishes<br/>or hands over its work"]
```

For example, a purchase: Roblox asks the receipts module to grant a product, the module changes the player's data, and the purchase id is saved in the same write as the item. Only after that save succeeds does the module tell Roblox the purchase is done, so a purchase is never granted twice and never lost. [Modules as plug-ins](modules.md) lists every point, and [Writing a small module](writing-a-module.md) shows both in code.

## In detail

The diagrams below use four participants:

| Participant | What it stands for |
|---|---|
| **Roblox** | the engine: a player arriving or leaving, `BindToClose`, `TeleportService` |
| **Game code** | your scripts and every function you gave the library: `run`, `validate`, listeners, `observe`... |
| **Library** | the instance `createStore` returned, with the modules you turned on |
| **DataStore** | the key that holds the player's record |

Two facts hold everywhere on this page:

- **The data lives in memory.** `read`, `update`, `apply` and `applyAll` never touch the DataStore and never yield. A save writes what memory holds.
- **Every write of a record is one `UpdateAsync`** whose transform checks that this server still owns the record ([Sessions and the lease](sessions.md)).

### 1. A player joins

With `bindPlayers`, the library loads each player who arrives. A game with its own policy calls `loadAsync(userId)` itself; the steps are the same.

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: player arrives (loadAsync)
    L->>D: fresh read of the key
    D-->>L: record, or nothing (new player)
    L->>D: UpdateAsync (write 1): take the record
    Note over L,D: in the transform: versions above the lists refused, each slice decoded with its stored serializer entry, the steps of every slice above its stored version in one order (moves between slices included), then each slice filled from the default and validated
    D-->>L: record owned by this session
    Note over L: freeze the values, arm the periodic save, modules resolve the load
    L->>G: signals.loaded(id)
    L->>G: canMoveValueChanged(id, true)
    L->>G: observe binders run
    G->>L: read, update, apply
```

**What happens.** The library reads the key without the cache, then sends write 1. Write 1 only changes the header of the record (the owner and the epoch); the migrated, filled and validated data stays in memory and reaches the key with the first save, so a load can never put a default over existing data. When another server holds the record, write 1 writes a release request instead, and the library polls the key until the record is free, or until the holder stayed still long enough to be taken over ([Changing server](sessions.md#changing-server)). A load gives up after 90 seconds.

The migrations and the validators run inside the transform, and the transform may run more than once for one load: that is why they must be pure. A slice the record never had starts from its `default` (its `studio` value in Studio), already at the last version of its lists. A slice the record never had but that receives a move starts just before that move instead, so it still gets what moves into it.  A slice that does not decode, does not validate, or whose migration fails refuses the whole load (`Corrupt`, `MigrationFailed`, `NewerData`, `Erased`, `Yielded`): nothing is reset, and `bindPlayers` sends the player away with your `loadFailed` message.

Then the values are deep-frozen, the session's periodic save is armed, and each module resolves the load (a gift waiting in the inbox, a trade left undecided). Only after all of that does your game see the session: `read` answers, `loaded` fires, `canMoveValueChanged` says value can move, and your `observe` binders run, in that order.

A player who rejoins the same server while the old session is still releasing is handled here: the new load waits for that release instead of asking the DataStore who holds the record.

| | Your game code may | Your game code may not |
|---|---|---|
| Before `loaded` | declare slices, operations, totals and uniques (totals and uniques before the first load) | expect data: `read` answers `nil`, `update` and `apply` answer `NotLoaded` |
| In a migration, `validate`, a serializer | compute from the value it is given | yield, read a clock, a random number or another slice |
| In `loaded`, an `observe` binder | read, update, apply, start a system and return its cleanup | yield: the binder is stopped where it yields and reported |

### 2. A write

A write is an operation (`apply`, `applyAll`) or a plain `update` on a slice handle. Here, an operation:

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    G->>L: apply(...) or applyAll(steps)
    L->>G: allow hooks, for each step
    L->>G: run(data, args)
    G-->>L: new value and result, or nil
    Note over G,L: run twice in Studio and tests (doubleRun)
    Note over L,D: checks: freeze, totals and uniques, validate, serializer, maxBytes, record size, reserved slice (Busy), canMoveValue rule
    Note over L: keep the new values in memory, mark the slices changed
    L->>G: slice.changed(id, new, old, op)
    L->>G: signals.applied(event)
    L-->>G: ok and value, or reason
    Note over D: not touched: the next save writes it
```

**What happens.** Each step runs on what the steps before it made, on a working copy: nothing is kept until every step was accepted. In Studio and in tests `run` is called twice on the same input and the two answers must be equal (`doubleRun`); a difference raises, naming the first path that differs. The amounts that move are measured by the library from the totals and uniques declared on the slice, never declared by the operation.

Once every step passed its checks, the library looks at the change as a whole. If it lowers a total or drops a unique item, **value leaves the record**, and that is allowed only while this server's ownership is confirmed ([When value can move](moving-value.md)). Then all the slices are kept, and only then are the listeners told: a `changed` listener finds the record as all the steps left it. `changed` and `applied` fire synchronously, before `apply` returns.

A plain `update` follows the same road with three differences: the reservation of a module is checked first (before the allow hooks, which an operation asks before its `run`, and `edit` is then not called), it fires `changed` but not `applied`, and it is not checked against the canMoveValue rule. An update that lowers a total raises in Studio and in tests (`strictUpdates`); in production it is applied, counted and reported, because value must leave through an operation ([Named operations](operations.md)).

| | Your game code may | Your game code may not |
|---|---|---|
| In `run` or an `edit` | change the private copy in place and return it (`writes = "copy"`), or clone along the path (`"clone"`); return `nil` to refuse | yield, read a clock or a random number, change state outside the value |
| In an allow hook | return a reason (`"Limited"`...) or `nil` | yield: a hook that raises or yields is reported and refuses nothing |
| In `changed`, `applied` | send the new value to the client, call `update` or `apply` again | yield: the listener is stopped and reported, the change already happened |

### 3. A save

A save is the only moment the DataStore is written while a player plays.

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    Note over G,D: what starts a save: the periodic timer (about 10 s), saveAsync, a purchase, a teleport, a release
    Note over L: budget: a save that can wait is delayed, 20 s at most
    L->>G: beforeSave hooks of the instance (id, last = false)
    G-->>L: apply, update, applyAll as at any time
    L->>G: beforeSave collectors
    G-->>L: new slice value, or nil
    Note over L: snapshot: revision + 1, encode the slices
    L->>D: UpdateAsync (write 2)
    Note over D: transform: still the owner? replace the slices, merge module zones, refuse 4 MiB or more
    D-->>L: written, cancelled or error
    Note over L: outcome: Saved, NotOwned, Failed or Unknown
    L->>G: signals.saved(id, outcome, rev)
    Note over L: modules hear afterSave (a purchase is answered here)
    L->>G: canMoveValueChanged, if changed
    Note over L: next save: one period later, or a retry after 1, 2, 4, 8 s
```

**What triggers it.** A change does **not** trigger a save: it marks its slice changed, and the next save carries it. Saves come from:

- the **periodic timer** of each session, about every 10 seconds. This save is also the renewal of the lease, so it is sent even when nothing changed. When the request budget of the server is low, a periodic save that only renews, or carries changes, waits for room, but never more than 20 seconds after the last one;
- **`saveAsync(id)`**, for a moment that matters to the game. It is limited to 6 per record per minute, and refused while the budget is low (`Failed`, nothing lost: the periodic save writes the change);
- a **module**, when its work must be durable now (a developer product, a transfer);
- a **teleport** or a **release** (sections 4 to 6).

A session sends one write at a time: a save asked while another is on its way is queued, and two queued saves become one.

**What happens.** The hooks of `store.beforeSave(hook)` run first, `hook(id, last)` for the record about to be saved, while its session is held: what one changes goes through `apply`, `update` or `applyAll` like any change, fires `changed`, and is in this save. `last` is true for the save that ends the session here (a release, a teleport, the shutdown), where the hooks run once, when the release is asked for, before the data becomes read-only. Then the `beforeSave` collectors of the slices run, so a feature that keeps state outside the slice (ammunition on an instance) hands it over; a value a collector returns is checked like any write and fires `changed`, with no operation. The snapshot is taken when the call leaves: every change made before that goes out in this save. The transform is pure and the service may run it several times. It writes only if this session still owns the record (the **storage fence**) and if this revision is newer than the last one stored, so a late copy of an old save never puts older data back. Zones of modules this server does not run are carried through unchanged ([Modules as plug-ins](modules.md)).

`NotOwned` means another server took the record: the session ends and `sessionLost` fires (`bindPlayers` sends the player away). `Failed` and `Unknown` keep the session, retry with back-off, and stop value moving until a save lands; a later write settles an `Unknown` and fires `saveResolved`. A save that finds a release request from another server stops value moving and releases the record (section 4, with the reason `Requested`).

| | Your game code may | Your game code may not |
|---|---|---|
| In a `beforeSave` hook of the instance | apply operations, update slices, run `applyAll` | yield: the hook stops, the save goes on, and it is reported |
| In a `beforeSave` collector | return a new value for its slice, or `nil` | yield: the slice keeps its value, the save goes on, and it is reported |
| In `saved` | log, count, update the interface | yield, so no `saveAsync` there (it yields) |

### 4. The player leaves

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: player leaves (releaseAsync)
    L->>G: beforeSave hooks of the instance (id, last = true)
    Note over L: session Releasing: value stops moving, updates are refused
    L->>G: canMoveValueChanged(id, false)
    Note over L: wait up to 5 s for a reserved slice (a trade being decided)
    L->>G: beforeSave collectors, last time
    L->>D: UpdateAsync: save and release
    D-->>L: Saved
    L->>G: signals.saved(id, "Saved", rev)
    Note over L: session removed: read answers nil, modules hear afterSave
    L->>G: observe cleanups
    L->>G: signals.released(id, "Saved")
```

**What happens.** From the moment the release starts, the data is read-only: `update` and `apply` answer `Releasing`, so nothing the player does in the last instants can be lost between the snapshot and the reply. The release is a save that also clears the owner; the record is free for the next server at once, with no lease to wait for.

A release that fails is tried again with back-off for 25 seconds. If it still did not land, the session ends with `Unknown` (`released(id, "Unknown")`): the lock stays in the key with the last saved data, and the next server takes the record over once the lease ran out (about 35 seconds).

| | Your game code may | Your game code may not |
|---|---|---|
| In a cleanup of `observe` | stop what the binder started, read the last state you kept | expect to change the record: the session is over |
| In `released` | log, free what you kept for that player | `update` or `apply` for that player: `NotLoaded` |

### 5. The server shuts down

#### Shutdown (`BindToClose`)

The library registers its own `BindToClose` when the instance is created: there is nothing to write.

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: BindToClose
    Note over L: closing: new loads answer Closing, value stops moving
    L->>G: signals.closing, closing() is true
    Note over L: modules hand over (beforeClose), 5 s at most
    loop every session, in parallel
        L->>G: beforeSave collectors, last time
        L->>D: UpdateAsync: save and release
        D-->>L: Saved
        L->>G: observe cleanups, released
    end
    L-->>R: returns when all ended (25 s max)
```

**What happens.** The closing mark is final: from here every load answers `Closing`, and every move of value is refused with `Closing`. The game is told at once, by `signals.closing` (and `store.closing()` answers true), so it stops opening a shop or a trade; its `beforeSave` hooks get the reason `"Shutdown"` with the last save. The modules are told next (an audit flushes its last batch). Then every session is released as in section 4, all at once, including loads still running and releases already on their way. Every call and every wait is cut to what is left of 25 seconds, so the callback returns before Roblox stops waiting.

#### An announced restart (`ServerRestartScheduled`)

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant R as Roblox
    participant G as Game code
    participant L as Library
    participant D as DataStore
    R->>L: ServerRestartScheduled(restartAt)
    L->>D: save every held record
    Note over L: nothing is closed or released, periodic saves go on
    G->>L: players keep playing
    L->>D: at restartAt - 10 s: save all again
    R->>L: the real shutdown
    L->>D: BindToClose: save and release all
```

**What happens.** A restart can come well after the time it announced, so the library keeps every session open and only makes sure little is lost: one save at the announcement, one shortly before. If your game wants the players elsewhere first, move them when the event fires, with `teleportAsync`.

| | Your game code may | Your game code may not |
|---|---|---|
| During a shutdown | let the library release everything | start a move of value or a load: both answer `Closing` |
| During an announced restart | teleport players away, keep playing | expect the sessions to have been released: they are still held |

### 6. A teleport to another place

```mermaid
%%{init: {"sequence": {"wrap": true, "messageAlign": "left", "width": 180, "actorMargin": 110, "noteMargin": 14, "messageMargin": 40}}}%%
sequenceDiagram
    autonumber
    participant G as Game code
    participant L as Library
    participant D as DataStore
    participant P as Other place
    G->>L: teleportAsync(userId, send, cancelled)
    Note over L: session Teleporting: read-only, value stops moving, no periodic save
    Note over L: wait up to 5 s for a reserved slice, or answer Busy
    L->>G: beforeSave collectors, last time
    L->>D: UpdateAsync: save and release, once
    alt Saved
        D-->>L: Saved
        L->>G: observe cleanups, released
        L->>G: send(): your TeleportService call
        P->>D: destination loads: the record is free
    else Failed or Unknown
        L-->>G: SaveFailed or SaveUnknown (player stays)
    end
```

**What happens.** The teleport is a release (section 4) whose write is tried once, followed by your `send` only when that write is `Saved`. Nothing of value travels with the player: the destination loads the record from the key and finds it free.

When the teleport does not happen, the answer says why. In most cases the player keeps a session on this server:

- `SaveFailed`: the write cannot have landed. The same session goes on, and value can move again after its next `Saved`.
- `SaveUnknown`: the write may have landed. The profile stays read-only, and the next write, sent at once in the background, tells: either the session is held again, or the release had landed and the record is loaded again here.
- `SendFailed`: saved and released, then `send` raised. The record is loaded again on this server, and `loaded` fires again.
- `Busy`: a reserved slice was still busy after 5 seconds. Nothing was written.
- `Releasing`: the player left meanwhile, or another release took the record. The player is not sent.
- `NotOwned`, `ReloadFailed`: another server took the record, or the record could not be loaded again after `send` raised. The session is over, and `sessionLost` tells it.

`bindPlayers` also listens to `TeleportInitFailed`: a player who was sent but never left gets their record loaded again.

| | Your game code may | Your game code may not |
|---|---|---|
| Between the call and `send` | show a loading screen | write to that player: the profile is read-only (`Releasing`) |
| In `send` | call `TeleportService:TeleportAsync`, which yields | put value in `TeleportData` |
| After a refusal | try again later, or keep the player here | assume the player is gone: they still have a session |

## Where your code runs

Every function you give the library, when it runs, and its rule. **No yield** means: run in a coroutine of its own, and stopped where it yields ([When game code yields](#when-game-code-yields)). **Pure** means: its answer depends only on its arguments, with no clock, no random number and no outside state.

| What you give | Given to | When it runs | Rule |
|---|---|---|---|
| `default`, `studio` | `slice` | at a load, for a slice the record never had (copied) | a plain value |
| `validate` | `slice` | at a load, and at every write of the slice (also on a collector's value) | pure, no yield, returns `true` to accept |
| `serializer` (`serialize`, `deserialize`), or each entry of a serializer list | `slice` | `deserialize` of the entry that wrote the stored form at a load, `serialize` of the last entry at every write check and every save | pure, no yield |
| `migrations` of a slice (each step's `up` or `move`, its `validate` and `totals`) | `slice`, `retiredSlice` | at a load, the steps above the stored version, inside the transform of write 1, possibly more than once | pure, no yield |
| `measure` | `slice.total` | before and after every write of the slice | pure, no yield |
| `list` | `slice.uniques` | before and after every write of the slice | pure, no yield |
| `run` | `slice.operation` | at each `apply`, `applyAll` step and module transfer; twice in Studio and tests | pure, no yield; returns the new value (or `nil`) and a result |
| `once` | `slice.operation` | after `run`, when the step passed its checks | pure, no yield; returns the id of the step |
| `edit` | `slice.update` | at the call, twice in Studio and tests | no yield; returns the new value or `nil` |
| allow hook | `allow`, `slice.allow` | before every operation and plain update of the game, and the debits of the modules; never before a credit or a purchase grant | no yield; returns a reason or `nil` |
| listener | `slice.changed` | after a change is kept, synchronously | no yield; may write again |
| save hook | `store.beforeSave` | at every save of a held record, before the collectors; once when its release, teleport or shutdown is asked for (`last`) | no yield; changes go through the normal calls |
| collector | `slice.beforeSave` | at every save, before the snapshot | no yield; returns a new value or `nil` |
| binder | `observe` | at `loaded`, and at once for every session already held | no yield; may return a cleanup |
| cleanup | returned by a binder | when the session ends, for any reason | an error is reported |
| listener | `store.signals.*` | when the signal fires, synchronously | no yield |
| `cancelled` | `loadAsync`, `teleportAsync` | polled while the call waits | returns `true` once the player is gone |
| `send` | `teleportAsync` | once, after the write that releases is `Saved` | may yield; an error loads the record again here |

## When game code yields

Every function of yours the library calls runs to its end in one go. Each runs in a coroutine of its own; one that yields (`task.wait`, a data store call, an event's `Wait`) is stopped where it yields, its thread is closed, and the rest of it never runs (requirement A12). What that means for each kind:

| Kind | When it yields |
|---|---|
| `run`, edit, validator, serializer, total, unique list | the operation or the update is refused with `Yielded`, and nothing changes |
| serializer, migration or validator at a load | the load is refused with `Yielded` |
| `beforeSave` collector | its slice keeps its value, the save goes on, and it is reported |
| listener, binder, plug-in hook | the change already happened: it is reported, and the other listeners run |
| grant of a receipt | the purchase is not acknowledged; if the grant changed the data before it yielded, its purchase id is kept with what it changed, so it is never granted twice |

Your own handlers that must not yield can use the same check: `Kura.noYield(fn, ...)` returns what `fn` returned, and raises "Yielding is not allowed" with the stack of the place it yielded. In a Lune spec of the game, `Testing.checkGameCode(declare)` calls each of these functions once, on the defaults or on samples you give, and fails on a yield or an error ([API](../reference/api.md)).
