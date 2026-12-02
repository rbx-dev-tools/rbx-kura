# Deploying a format change

A new codec entry or a new migration step changes how a slice is stored. While a build rolls out,
servers of the previous build still run: with the default `rollout = "atOnce"`, the new build
writes its newest format from its first save, and a server of the previous build refuses those
records with `NewerData` before it takes the lock. Nothing is lost, but a player it sends away
cannot play there until it is updated, and a rollback to the previous build sends away every
player the new build saved.

`rollout = "twoStep"` removes that cost for the changes that have a way back. It is the form for a
released game; before release, keep `atOnce` and wipe outdated data instead
([options](../reference/options.md#rollout)).

## How it works

Each slice is stored in a **pair of versions**: the entry of its codec list that encoded it, and
the number of its migration steps its value has been through. A build's **newest pair** is the
length of both lists. With `twoStep`, a save writes each slice in the newest pair whose switch is
on, among the pairs the build can write:

- the switch of a pair is `schema.<slice>.codec<c>.v<m>`, in the switches module
  ([audit and switches](../modules/audit-and-switches.md));
- a build can write a pair below its newest one when every step above it declares `down`, the
  way back: the save runs the `down` of each step from the newest version back to that pair, on
  a copy, then the codec entry of that pair;
- when no switch of the slice is on, or the newest pair's is, the newest pair.

A tool switches on the pairs of a build once every server of the universe runs it. Until then,
the new build writes the pairs of the previous one, which the previous build reads: a rollback
loses nothing, a new player's record included.

## The instance and a step with its way back

`twoStep` needs the switches module: without it the first load raises in Studio, and on a live
server every load is refused. `asTable` is a helper of your game that narrows an `unknown` value
to a table, or nil. The switches need the services before the instance exists, so the game makes
them itself, `services = PlayerData.createRobloxServices()` on a server (a memory world's in a
spec), and hands the same ones to the instance.

<!-- example: rollout/twoStepGame -->
```luau
local isStudio = services.server.isStudio
local environment: "studio" | "production" = if isStudio then "studio" else "production"
local playerData = PlayerData.createPlayerData({
    services = services,
    game = "mygame",
    dataVersion = 1,
    rollout = "twoStep",
})
-- Before any player is loaded: the switches say which pair of versions each slice is saved in.
local name =
    PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
PlayerData.createSwitches(playerData, {
    read = function(): unknown -- without the read cache
        return (services.dataStores.getFresh(name.store, "switches"))
    end,
    clock = services.clocks.clock,
    time = services.clocks.time,
    spawn = services.tasks.spawn,
    wait = services.tasks.wait,
    warn = services.report.warn,
    count = services.report.count,
})

type Inventory = { coins: number }
local inventory = playerData.slice<<Inventory>>({
    key = "inventory",
    default = { coins = 0 },
    migrations = {
        -- 1: `gold` is called `coins`. `down` is the way back to version 0, the shape the
        -- build before this one reads: pure, given a copy, never yields.
        {
            up = function(old: unknown): unknown
                local fields = asTable(old)
                return { coins = if fields then fields.gold else 0 }
            end,
            down = function(new: unknown): unknown
                local fields = asTable(new)
                return { gold = if fields then fields.coins else 0 }
            end,
        },
    },
})
```

`down` is pure, never yields and is given a copy, like `up`. A save whose `down` raises writes the
slice in its newest pair instead, warns and counts `slices.down.failed`: the save is never lost,
but a server of the previous build refuses that record until a later save writes the older pair.

## The tool

`playerData.schema()` gives the newest pair of every slice of the build it runs in, with the name
of its switch, so the tool needs no list of its own. An admin command run on a server of the new
build:

<!-- example: rollout/switchOnBuild -->
```luau
-- Run once every server of the universe runs this build, from an admin command on one of them.
local isStudio = game:GetService("RunService"):IsStudio()
local environment: "studio" | "production" = if isStudio then "studio" else "production"
local name =
    PlayerData.buildName({ game = "mygame", environment = environment, dataVersion = 1 }, "switches", nil, isStudio)
game:GetService("DataStoreService"):GetDataStore(name.store):UpdateAsync("switches", function(old)
    -- The other switches stay as they are: this adds the pairs of this build.
    local switches: { [string]: boolean } = if type(old) == "table" then table.clone(old) else {}
    for _, pair in playerData.schema() do
        switches[pair.switch] = true -- "schema.inventory.codec0.v1"
    end
    return switches
end)
```

The switches are read every 30 seconds. A server that cannot read them keeps writing the pair it
wrote last, so a stale store never moves a slice to a newer pair.

## The steps of a deployment

1. **The first time**: turn `twoStep` on in the build that is live, and once it runs on every
   server, run the tool on it. Its pairs are now switched on.
2. **Publish the new build.** Its servers write the pairs of the previous build; the previous
   build reads every record, so the servers can be replaced at any pace, and a rollback is safe.
3. **Once every server runs the new build, run the tool on it.** Within one poll of the switches,
   every server writes the new pairs. From now on a rollback to the previous build refuses the
   records saved since, with `NewerData`, before writing anything: they wait for the new build.
4. The next format change starts again at step 2.

## What cannot go in two steps

- **A step with no `down`**: a slice with such a step above the switched pair writes its newest
  pair, and a server of the previous build refuses those records, as with `atOnce`.
- **A move between slices** cannot declare `down` (the way back would need the other slice), and
  neither can the step of the source that drops what moved: both slices write their newest pair
  at once. Publish a move when a short refusal on the servers of the previous build is acceptable.

## Refusing what the build does not declare

By default a build keeps what it does not know: a field a newer build added, or one an old build
left, stays in the record and is saved again (A21, `keep`). A game that wants a closed schema
sets `unknownSlices = "refuse"` on the instance, and `unknownFields = "refuse"` on the instance
or on one slice. A load whose record holds a slice, or a field, the build does not declare then
answers `UnknownKeys` before the lock, with the slice and the path, and writes nothing. It finds a
field renamed without a migration, and a slice removed by mistake.

- **Turn it on in Studio and in your specs first**: `Testing.checkMigrations` takes the same two
  options, and an old sample that holds a field the build dropped fails there with the slice and the
  path, never on a player.
- **Drop old fields by a migration first**: a game that turns it on while its records still hold
  fields of an old build refuses those players. A step that removes the field, shipped one version
  before, clears them.
- **With two builds live, or `twoStep`**, a refusing build turns away the records a newer build
  wrote, since they hold a field it does not declare. That is what the option asks for; leave it
  `keep` while a deployment runs two builds.

## Testing it

`Testing.checkMigrations` ([Studio and testing](studio-and-testing.md#snapshots-and-past-records))
replays every kept sample through the current build, then writes each loaded value back in every
older pair the snapshot files show a build wrote, through the `down` steps and that pair's codec
entry, and loads it again: a way back that loses or changes something fails, naming the file, the
sample and the pair.
