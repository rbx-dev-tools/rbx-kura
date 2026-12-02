-- The replay of every past sample through the current build (requirement S9, design 30.8), for a
-- Lune spec of a game, next to `snapshot`. For each `v<m>.json` the snapshot test kept, oldest
-- first, each sample is loaded as a real load would: a record of format 2 assembled from the file
-- and, for each slice of its `others`, the kept sample of that slice at that version
-- (`assembleRecord`), given to the library's own `prepareLoad` for the kind of record that holds
-- the slice (N7): the codec entry of each stored version, then the missing steps and moves in the
-- sealed order. It fails when the load is refused (a step that raises, a validator that refuses,
-- a value a data store would not take), and when a slice of the result does not survive a save and
-- a load (`checkRoundTrips`). With `down` steps, each loaded value is also written back in every
-- older pair the files show a build wrote, and loaded again from it (`checkWayBack`, S3). A file
-- of a slice below one of its moves, written while the source was already past the move's label,
-- is the late move of design 30.4, named with both files.
-- Then a new record of each kind the game declares slices for is loaded, with the defaults and
-- with the studio values, and checked the same way. Declarations that cannot work together raise
-- first. Raises once, with every failure, each naming its file and its sample.
local NamingTypes = require("../core/naming/NamingTypes")
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local assembleRecord = require("./assembleRecord")
local checkRoundTrips = require("./checkRoundTrips")
local checkWayBack = require("./checkWayBack")
local declaredRegistry = require("./declaredRegistry")
local holdsSlice = require("../core/slices/holdsSlice")
local listsOf = require("../core/slices/listsOf")
local prepareLoad = require("../core/slices/prepareLoad")
local readSnapshotFile = require("./readSnapshotFile")
local sealDeclarations = require("../core/slices/sealDeclarations")
local sliceFiles = require("./sliceFiles")
local sliceKeys = require("./sliceKeys")
local stepName = require("../core/slices/stepName")

local function checkMigrations(options: TestingTypes.CheckMigrationsOptions)
    local registry =
        declaredRegistry(options.declare, { slices = options.unknownSlices, fields = options.unknownFields })
    local unsealed = sealDeclarations(registry, "checkMigrations")
    local seal = registry.seal
    if unsealed ~= nil or seal == nil then
        error(`checkMigrations: the declarations cannot work together: {unsealed or "?"}`, 0)
    end
    local files, json = options.files, options.json
    local problems: { string } = {}
    -- Each file read once, kept with nil when it does not exist or cannot be read.
    local cache: { [string]: { file: TestingTypes.SnapshotFile? } } = {}
    local function kept(key: string, version: number): TestingTypes.SnapshotFile?
        local path = `{options.folder}/{key}/v{version}.json`
        if cache[path] == nil then
            local file, problem = readSnapshotFile(files, json, path, key)
            if problem ~= nil then
                table.insert(problems, problem)
            end
            cache[path] = { file = file }
        end
        return cache[path].file
    end

    -- A move of the file's slice above its version whose source the file shows past the label.
    local function lateMove(file: TestingTypes.SnapshotFile, entry: SliceTypes.Entry): string?
        local moves: { [number]: { [string]: number } } = seal.reads[entry.key] or {}
        for version = (file.version or 0) + 1, #entry.migrations do
            local reads: { [string]: number } = moves[version] or {}
            for source, after in reads do
                local numbers = file.others[source]
                if numbers ~= nil and numbers.version > after then
                    local move = stepName(entry.key, version, entry.migrations[version].label)
                    return `{file.name}: {move} reads {source} after its step {after}, and this file was written with {source} at step {numbers.version} ({options.folder}/{source}/v{numbers.version}.json): the move was added after {source} dropped what it reads (design 30.4)`
                end
            end
        end
        return nil
    end

    for _, key in sliceKeys(registry) do
        -- Every key of `sliceKeys` is declared in the registry.
        local lists = listsOf(registry, key) :: SliceTypes.Lists
        local entry = registry.slices[key]
        local kind: NamingTypes.RecordKind = lists.kind or "player"
        local versions = sliceFiles(files, `{options.folder}/{key}`).versions
        -- The pairs builds wrote the slice in, from its files: a save with `rollout = "twoStep"`
        -- may write any of them again (S3).
        local older: { SliceTypes.Pair } = {}
        for _, version in versions do
            local file = kept(key, version)
            if file ~= nil and file.version == version then
                table.insert(older, { codec = file.codec, version = version })
            end
        end
        for _, version in versions do
            local file = kept(key, version)
            if file == nil then
                continue
            elseif file.version ~= version then
                table.insert(problems, `{file.name} says it holds version {file.version or "none"}`)
                continue
            end
            local late = if entry ~= nil then lateMove(file, entry) else nil
            if late ~= nil then
                table.insert(problems, late)
                continue
            end
            for position in file.stored do
                local where = `{file.name}, sample {position}`
                local prepared = prepareLoad(registry, assembleRecord(file, position, kept), false, kind)
                if prepared.ok then
                    checkRoundTrips(registry, prepared.data, json, where, problems)
                    if entry ~= nil then
                        checkWayBack(registry, entry, prepared.data[key], older, kind, json, where, problems)
                    end
                else
                    table.insert(problems, `{where}: the load is refused ({prepared.reason}): {prepared.detail or ""}`)
                end
            end
        end
    end

    -- A new record of a kind, from the defaults and from the studio values, when the game
    -- declares slices for that kind.
    local function loadNew(kind: NamingTypes.RecordKind)
        local holds = false
        for _, key in registry.order do
            holds = holds or holdsSlice(registry.slices[key].kind, kind)
        end
        if not holds then
            return
        end
        for _, studio in { false, true } do
            local where = `a new {kind} record{if studio then " with the studio values" else ""}`
            local prepared = prepareLoad(registry, assembleRecord(nil, 0, kept), studio, kind)
            if prepared.ok then
                checkRoundTrips(registry, prepared.data, json, where, problems)
            else
                table.insert(problems, `{where}: the load is refused ({prepared.reason}): {prepared.detail or ""}`)
            end
        end
    end
    -- A world record holds the slices a profile holds (`holdsSlice`): it would add nothing.
    loadNew("player")
    loadNew("slot")
    loadNew("member")
    if #problems > 0 then
        error(`checkMigrations failed (S9):\n{table.concat(problems, "\n")}`, 0)
    end
end

return checkMigrations
