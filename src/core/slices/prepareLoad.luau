-- What a session will hold if it takes this record, or why it must not (design 10, 30.3). Pure: it
-- runs inside write 1, on copies, and on a refusal nothing is written and no lock is taken.
--
-- A record that holds a slice this build declares at a codec version or a migration version above
-- its lists is refused first, as "NewerData" (S3, `findNewerData`). The stored form of every
-- declared slice is then checked before any codec runs (`validateSerialized`, I6): a data store
-- never wrote a form it refuses, so such a slice is "Corrupt". Then, for each declared slice in
-- order: decode with the codec entry of its stored codec version (none at 0), run the steps above
-- its stored migration version (`runSteps`), fill from the default, validate, and check what the
-- next save would write, the value through its last codec entry, as an edit is checked
-- (`isStorable`), because `JSONDecode` keeps bytes that are not UTF-8. A slice the record does
-- not hold starts from its default (or its studio value) at its last version and runs no step
-- (S2). The moves between slices of design 30.4 are not built yet.
--
-- One failed step refuses the load with "MigrationFailed" (S2), and so does a slice that a step of
-- this load produced and that its validator refuses (S5); a slice that does not decode or validate
-- otherwise refuses it with "Corrupt" (I4), as does one whose live value would hold a buffer
-- (checkSlice). A slice is never reset to its default. Slices this build does not declare are not
-- looked at, nor are their numbers. A codec, a step or a validator that yields refuses the load
-- with "Yielded" (A12).
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local containsBuffer = require("../../libraries/containsBuffer")
local deepCopy = require("../../libraries/deepCopy")
local fillFromDefault = require("./fillFromDefault")
local findNewerData = require("./findNewerData")
local isStorable = require("../../libraries/isStorable")
local runSteps = require("./runSteps")
local stepName = require("./stepName")
local validateSerialized = require("./validateSerialized")

local function refuse(reason: SliceTypes.LoadRefusal, detail: string): SliceTypes.Prepared
    return { ok = false, reason = reason, detail = detail, data = {}, versions = {}, codecs = {}, migrated = {} }
end

local function prepareLoad(
    registry: SliceTypes.Registry,
    record: RecordTypes.Record,
    isStudio: boolean
): SliceTypes.Prepared
    local newer = findNewerData(registry, record.meta)
    if newer ~= nil then
        return refuse("NewerData", newer)
    end

    local slices: { [string]: unknown } = {}
    for _, key in registry.order do
        local stored = record.data[key]
        local problem = validateSerialized(stored)
        if problem ~= nil then
            return refuse("Corrupt", `slice "{key}" holds a stored form a data store refuses: {problem}`)
        end
        slices[key] = deepCopy(stored)
    end

    local detect = registry.detectYields ~= false
    local storedVersions, storedCodecs = record.meta.versions or {}, record.meta.codecs or {}
    local data: { [string]: unknown } = {}
    local versions: { [string]: number } = {}
    local codecs: { [string]: number } = {}
    local migrated: { string } = {}
    for _, key in registry.order do
        local entry = registry.slices[key]
        local value = slices[key]
        -- With `rollout = "atOnce"`, every slice is written at the end of both its lists.
        versions[key] = #entry.migrations
        codecs[key] = #entry.codecs
        if value == nil then
            -- A slice the record never had starts from the default, already at its last version.
            local start = if isStudio and entry.studio ~= nil then entry.studio else entry.default
            data[key] = deepCopy(start)
            continue
        end
        local codecVersion = storedCodecs[key] or 0
        local codec = entry.codecs[codecVersion]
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
        local from = storedVersions[key] or 0
        local stepped, ran, problem, yielded = runSteps(entry, value, from, detect)
        if problem ~= nil then
            return refuse(if yielded then "Yielded" else "MigrationFailed", problem)
        end
        value = fillFromDefault(stepped, entry.default)
        local refused, passed = callGame(detect, entry.validate, value)
        if refused ~= nil and refused.kind == "Yielded" then
            return refuse("Yielded", `slice "{key}" yielded in its validator: {refused.traceback}`)
        elseif refused ~= nil or passed ~= true then
            local explain = entry.explain
            local mismatch = if refused == nil and explain ~= nil then explain(value) else nil
            local because = if refused ~= nil
                then `: it raised {refused.traceback}`
                elseif mismatch ~= nil then ` ({mismatch})`
                else ""
            if ran > 0 then
                -- The validator of the slice checks the last step (S5).
                local last = #entry.migrations
                return refuse(
                    "MigrationFailed",
                    `{stepName(key, last, entry.migrations[last].label)}: the slice's validator refuses what it produced{because}`
                )
            elseif refused ~= nil then
                return refuse("Corrupt", `slice "{key}" raised in its validator{because}`)
            end
            return refuse("Corrupt", `slice "{key}" does not pass its validator{because}`)
        end
        -- What the next save would write: the value through its last codec, as an edit is checked.
        local again: unknown = value
        local encode = entry.encode
        if encode ~= nil then
            local encodeFailure, encoded = callGame(detect, encode, value)
            if encodeFailure ~= nil then
                local encodeYielded = encodeFailure.kind == "Yielded"
                return refuse(
                    if encodeYielded then "Yielded" else "Corrupt",
                    `slice "{key}" does not encode again once decoded: {encodeFailure.traceback}`
                )
            end
            again = encoded
        end
        local storable, notStorable = isStorable(again)
        if not storable then
            return refuse(
                "Corrupt",
                `slice "{key}" holds, once decoded, {notStorable or "a value a data store refuses"}`
            )
        end
        if containsBuffer(value) then
            -- A live value holds no buffer (checkSlice): a step of the game turns one into what the
            -- slice holds now, such as a string for codecs.bytes.
            return refuse("Corrupt", `slice "{key}" holds a buffer in its live value`)
        end
        data[key] = value
        if ran > 0 then
            table.insert(migrated, key)
        end
    end
    return { ok = true, data = data, versions = versions, codecs = codecs, migrated = migrated }
end

return prepareLoad
