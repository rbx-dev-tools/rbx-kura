-- What a session will hold if it takes this record, or why it must not (design 10, 30.3). It runs
-- inside write 1, on copies, and on a refusal nothing is written and no lock is taken. Pure but
-- for the seal of the registry (`sealDeclarations`), computed once and kept.
--
--   1. Declarations that cannot work together refuse every load ("MigrationFailed").
--   2. A slice this build declares, live or retired, stored at a codec version or a migration
--      version above its lists is refused first, as "NewerData" (S3, `findNewerData`).
--   3. The stored form of every declared slice is checked before any codec runs
--      (`validateSerialized`, I6): a data store never wrote a form it refuses, so it is "Corrupt".
--   4. Each slice the record holds is decoded with the codec entry of its stored codec version
--      (none at 0); a decoder that raises is "Corrupt".
--   5. The steps run, every slice above its version, in the sealed order (`runSteps`), with the
--      moves between slices and their totals (S6). A slice the record does not hold starts before
--      its first move, with nil, so a slice added to the game still receives what moves into it;
--      a slice with no move, or whose first move has a source the record holds past its label,
--      starts from its default (or its studio value) at its last version and runs nothing (S2).
--      A record that holds no data of any declared slice, a new player, runs no step at all.
--   6. Each live slice is filled, validated and checked as the next save would write it
--      (`finishSlice`).
--   7. Every retired slice is in `removed`, at one above its list: the next save removes its data.
--   8. With `unknownSlices` or `unknownFields` on "refuse", a slice or a field this build does not
--      declare refuses the load as "UnknownKeys" (A21, `findUnknownKeys`), on the copy, before
--      anything is written.
--
-- One failed step refuses the load with "MigrationFailed" (S2, S5, S6). A slice is never reset
-- to its default. Slices this build does not declare are not looked at, nor are their numbers. A
-- codec, a step, a total or a validator that yields refuses the load with "Yielded" (A12).
--
-- `kind` is the kind of the record (N7): every step above runs on the slices, live and retired,
-- that records of that kind hold (`holdsSlice`), and on no other; nil takes every slice, as a
-- tool does. A move never crosses kinds (the seal refuses it), so the sealed order restricted to
-- one kind is an order of that kind (design 30.13).
local NamingTypes = require("../naming/NamingTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local deepCopy = require("../../libraries/deepCopy")
local findNewerData = require("./findNewerData")
local findUnknownKeys = require("./findUnknownKeys")
local finishSlice = require("./finishSlice")
local holdsSlice = require("./holdsSlice")
local listsOf = require("./listsOf")
local runSteps = require("./runSteps")
local sealDeclarations = require("./sealDeclarations")
local validateSerialized = require("./validateSerialized")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return {
        ok = false,
        reason = reason,
        detail = detail,
        data = {},
        versions = {},
        codecs = {},
        held = {},
        migrated = {},
    }
end

-- Where a live slice the record does not hold starts: before its first move, unless that move
-- reads a source the record holds past its label, or it has none.
local function startOf(entry: SliceTypes.Entry, seal: SliceTypes.Seal, walk: SliceTypes.Walk): number
    for version, step in entry.migrations do
        if step.move ~= nil then
            local reads: { [string]: number } = seal.reads[entry.key][version] or {}
            for source, after in reads do
                if walk.held[source] and walk.positions[source] > after then
                    return #entry.migrations
                end
            end
            return version - 1
        end
    end
    return #entry.migrations
end

local function prepareLoad(
    registry: SliceTypes.Registry,
    record: RecordTypes.Record,
    isStudio: boolean,
    kind: NamingTypes.RecordKind?
): SliceTypes.Prepared
    local unsealed = sealDeclarations(registry, "a load")
    local seal = registry.seal
    if unsealed ~= nil or seal == nil then
        return refuse("MigrationFailed", `the declarations of the slices cannot work together: {unsealed or "?"}`)
    end
    local newer = findNewerData(registry, record.meta, kind)
    if newer ~= nil then
        return refuse("NewerData", newer)
    end

    -- The slices of this kind of record, retired ones first as the seal orders them.
    local function ofKind(key: string): boolean
        local lists = listsOf(registry, key)
        return lists ~= nil and (kind == nil or holdsSlice(lists.kind, kind))
    end
    local retiredKeys: { string } = {}
    local declaredRetired: { string } = registry.retiredOrder or {}
    for _, key in declaredRetired do
        if ofKind(key) then
            table.insert(retiredKeys, key)
        end
    end
    local liveKeys: { string } = {}
    for _, key in registry.order do
        if ofKind(key) then
            table.insert(liveKeys, key)
        end
    end
    local keys: { string } = table.clone(retiredKeys)
    table.move(liveKeys, 1, #liveKeys, #keys + 1, keys)
    local detect = registry.detectYields ~= false
    local storedVersions, storedCodecs = record.meta.versions or {}, record.meta.codecs or {}
    local walk: SliceTypes.Walk = { values = {}, positions = {}, held = {}, ran = {} }
    local versions: { [string]: number } = {}
    local codecs: { [string]: number } = {}
    local holdsAny = false
    local held: { [string]: SliceTypes.Pair } = {}
    for _, key in keys do
        local lists = listsOf(registry, key)
        if lists == nil then
            continue
        end
        local retired = registry.slices[key] == nil
        local version = storedVersions[key] or 0
        -- With `rollout = "atOnce"`, a live slice is written at the end of both its lists, and a
        -- retired one is stored as its number alone, one above its list.
        versions[key] = #lists.migrations + (if retired then 1 else 0)
        codecs[key] = if retired then 0 else #lists.codecs
        local stored = record.data[key]
        local problem = validateSerialized(stored)
        if problem ~= nil then
            return refuse("Corrupt", `slice "{key}" holds a stored form a data store refuses: {problem}`)
        elseif stored == nil or (retired and version > #lists.migrations) then
            continue
        end
        local value: unknown = deepCopy(stored)
        local codecVersion = storedCodecs[key] or 0
        local codec = lists.codecs[codecVersion]
        if codec ~= nil then
            local failure, decoded = callGame(detect, codec.decode, value)
            if failure ~= nil then
                if failure.kind == "Yielded" then
                    return refuse("Yielded", `slice "{key}" yielded in its codec {codecVersion}: {failure.traceback}`)
                end
                return refuse(
                    "Corrupt",
                    `slice "{key}" does not decode with its codec {codecVersion}: {failure.traceback}`
                )
            end
            value = decoded
        end
        walk.values[key] = value
        walk.positions[key] = version
        walk.held[key] = true
        holdsAny = true
        if not retired then
            held[key] = { codec = codecVersion, version = version }
        end
    end
    -- Where each slice the record does not hold starts.
    for _, key in keys do
        if walk.held[key] then
            continue
        end
        local entry = registry.slices[key]
        local lists = listsOf(registry, key)
        local start = if lists ~= nil then #lists.migrations else 0
        if entry ~= nil and holdsAny then
            start = startOf(entry, seal, walk)
        end
        walk.positions[key] = start
        walk.held[key] = false
        if entry ~= nil and start == #entry.migrations then
            -- Already at its last version: the default, or the studio value.
            walk.values[key] = deepCopy(if isStudio and entry.studio ~= nil then entry.studio else entry.default)
        end
    end

    local problem, yielded = runSteps(registry, seal, walk, detect)
    if problem ~= nil then
        return refuse(if yielded then "Yielded" else "MigrationFailed", problem)
    end

    local data: { [string]: unknown } = {}
    local migrated: { string } = {}
    for _, key in liveKeys do
        local entry = registry.slices[key]
        local stepped = walk.values[key]
        local ran = walk.ran[key] or 0
        if stepped == nil then
            -- A move into a slice the record did not hold gave it nothing: its default.
            stepped = deepCopy(if isStudio and entry.studio ~= nil then entry.studio else entry.default)
        end
        local value: unknown, reason: SliceTypes.LoadRefusal?, detail: string? =
            finishSlice(entry, stepped, ran, detect)
        if reason ~= nil then
            return refuse(reason, detail or "")
        end
        data[key] = value
        if ran > 0 then
            table.insert(migrated, key)
        end
    end
    local unknown = findUnknownKeys(record, registry, { kind = kind, values = data })
    if unknown ~= nil then
        return refuse(
            "UnknownKeys",
            if unknown.path == ""
                then `the record holds the slice "{unknown.slice}", which this build does not declare`
                else `slice "{unknown.slice}" holds the field "{unknown.path}", which this build does not declare`
        )
    end
    for _, key in retiredKeys do
        if (storedVersions[key] or 0) ~= versions[key] or record.data[key] ~= nil then
            -- The unlocked mode writes its removal with its first save (C3).
            table.insert(migrated, key)
        end
    end
    return {
        ok = true,
        data = data,
        versions = versions,
        codecs = codecs,
        held = held,
        migrated = migrated,
        removed = if #retiredKeys > 0 then table.clone(retiredKeys) else nil,
    }
end

return prepareLoad
