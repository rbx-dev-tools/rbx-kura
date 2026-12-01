-- The check that a game's code never yields nor raises where the library calls it (requirement
-- A12), for a Lune spec of the game, next to `checkDeclarations`:
--
--   checkGameCode(function(playerData)
--       Inventory.declare(playerData)
--       Shop.declare(playerData)
--   end)
--
-- It declares the game on an instance of the test world, then calls each function of the game
-- once, through the yield check: for every slice, on its sample (`samples[key]`, else its Studio
-- value, else its default), the validator, the codec (encode, then decode of what it encoded),
-- each migration and its validator, each total and the unique list; each record migration and its
-- totals, on the samples of the slices it reads. A migration is written for an older shape and may
-- raise on the current sample: only its yield is a failure. Then it plays one visit on the memory world (a
-- load, an update of each slice to its sample, a save, a release, a load on a second server), so
-- every hook, listener, collector, binder and plug-in the game registered runs once where the
-- library calls it, and whatever the library reports is a failure. Raises with every failure,
-- each with the function it names and its stack; a function that yields is stopped there.
local PlayerDataTypes = require("../PlayerDataTypes")
local TestingFormat = require("./TestingFormat")
local callGame = require("../libraries/callGame")
local createMemoryWorld = require("./createMemoryWorld")
local createPlayerData = require("../core/store/createPlayerData")
local deepCopy = require("../libraries/deepCopy")
local failureVerb = require("../libraries/failureVerb")

type Definition = PlayerDataTypes.SliceDefinition<unknown>

local function checkGameCode(declare: (playerData: PlayerDataTypes.PlayerData) -> (), samples: { [string]: unknown }?)
    local world = createMemoryWorld()
    local config: PlayerDataTypes.Config = { game = TestingFormat.CHECK_GAME, dataVersion = 1 }
    local services = world.server(TestingFormat.CHECK_SERVER)
    local playerData = createPlayerData(services, config)
    local problems: { string } = {}
    local definitions: { Definition } = {}
    local moves: { PlayerDataTypes.RecordMigration } = {}

    -- `strict` false: a raise is not a failure, only a yield (a migration written for an older
    -- shape may raise on the current sample, and runs only on records of that shape).
    local function try<A...>(label: string, strict: boolean, fn: (A...) -> ...unknown, ...: A...): unknown
        local failure, value = callGame(true, fn, ...)
        if failure ~= nil and (strict or failure.kind == "Yielded") then
            table.insert(problems, `{label} {failureVerb(failure.kind)}: {failure.traceback}`)
            return nil
        end
        return value
    end

    -- What the game declares on the handle of each slice, and the handle itself for the visit.
    local handles: { [string]: PlayerDataTypes.Slice<unknown> } = {}
    local totalsOf: { [string]: { [string]: (data: unknown) -> number } } = {}
    local uniquesOf: { [string]: (data: unknown) -> { [string]: boolean } } = {}

    local declared = table.clone(playerData)
    declared.slice = function<T>(definition: PlayerDataTypes.SliceDefinition<T>): PlayerDataTypes.Slice<T>
        local key = definition.key
        local handle = playerData.slice(definition)
        -- T is erased for the lists of declarations, as it is for the registry.
        table.insert(definitions, (definition :: unknown) :: Definition)
        handles[key] = (handle :: unknown) :: PlayerDataTypes.Slice<unknown>
        totalsOf[key] = {}
        local watched = table.clone(handle)
        watched.total = function(name: string, measure: (data: T) -> number)
            handle.total(name, measure)
            totalsOf[key][name] = (measure :: unknown) :: (data: unknown) -> number -- T erased, as above
        end
        watched.uniques = function(list: (data: T) -> { [string]: boolean })
            handle.uniques(list)
            uniquesOf[key] = (list :: unknown) :: (data: unknown) -> { [string]: boolean } -- T erased, as above
        end
        return watched
    end
    declared.recordMigration = function(definition: PlayerDataTypes.RecordMigration)
        table.insert(moves, definition)
        playerData.recordMigration(definition)
    end
    declare(declared)

    local sampleOf: { [string]: unknown } = {}
    for _, definition in definitions do
        local key = definition.key
        local given = if samples ~= nil then samples[key] else nil
        local sample = if given ~= nil
            then given
            elseif definition.studio ~= nil then definition.studio
            else definition.default
        sampleOf[key] = sample
        local slice = `slice "{key}":`
        local validate = definition.validate
        if validate ~= nil then
            try(`{slice} validate`, true, validate, deepCopy(sample))
        end
        local codec = definition.codec
        if codec ~= nil then
            local stored = try(`{slice} codec encode`, true, codec.encode, deepCopy(sample))
            if stored ~= nil then
                try(`{slice} codec decode`, true, codec.decode, stored)
            end
        end
        local migrations: { PlayerDataTypes.Migration } = definition.migrations or {}
        for _, migration in migrations do
            local migrated = try(`{slice} migration "{migration.name}"`, false, migration.up, deepCopy(sample))
            local check = migration.validate
            if check ~= nil and migrated ~= nil then
                try(`{slice} validate of migration "{migration.name}"`, false, check, migrated)
            end
        end
        for name, total in totalsOf[key] do
            try(`{slice} total "{name}"`, true, total, deepCopy(sample))
        end
        local uniques = uniquesOf[key]
        if uniques ~= nil then
            try(`{slice} uniques`, true, uniques, deepCopy(sample))
        end
    end
    for _, move in moves do
        -- A copy of the samples for each call: a function that changes what it is given changes
        -- nothing else.
        local function input(): { [string]: unknown }
            local slices: { [string]: unknown } = {}
            for _, key in move.reads do
                slices[key] = deepCopy(sampleOf[key])
            end
            return slices
        end
        try(`record migration "{move.name}"`, false, move.up, input())
        local moveTotals: { [string]: (slices: { [string]: unknown }) -> number } = move.totals or {}
        for name, total in moveTotals do
            try(`total "{name}" of record migration "{move.name}"`, false, total, input())
        end
    end

    -- One visit, so the hooks run where the library calls them; the library reports what fails.
    -- It runs in a thread of the world, which the clock of the world moves on.
    local function visit()
        local loaded = playerData.loadAsync(TestingFormat.CHECK_USER)
        if not loaded.ok then
            table.insert(problems, `the load of a new player was refused ({loaded.reason})`)
            return
        end
        for _, definition in definitions do
            local result = handles[definition.key].update(TestingFormat.CHECK_USER, function(_: unknown): unknown
                return deepCopy(sampleOf[definition.key])
            end)
            if not result.ok then
                table.insert(
                    problems,
                    `slice "{definition.key}": an update to its sample was refused ({result.reason})`
                )
            end
        end
        playerData.saveAsync(TestingFormat.CHECK_USER)
        playerData.releaseAsync(loaded.value)
        local again = createPlayerData(world.server(TestingFormat.CHECK_OTHER_SERVER), config)
        declare(again)
        again.loadAsync(TestingFormat.CHECK_USER)
    end
    local visited = false
    services.tasks.spawn(function()
        visit()
        visited = true
    end)
    local waited = 0
    while not visited and waited < TestingFormat.CHECK_VISIT_SECONDS do
        world.advance(1)
        waited += 1
    end
    if not visited then
        table.insert(problems, `the visit did not end within {TestingFormat.CHECK_VISIT_SECONDS} seconds`)
    end
    for _, failure in world.failures do
        table.insert(problems, failure)
    end
    if #problems > 0 then
        error(`the game code failed the check (A12):\n{table.concat(problems, "\n")}`, 0)
    end
end

return checkGameCode
