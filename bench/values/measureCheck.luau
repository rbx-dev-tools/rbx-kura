-- What the check of an edit costs on each profile (requirement E7, design 19.4), in microseconds:
-- the whole value walked and measured by the encoder, as `checkSlice` did before, against the
-- check of the tables new since the last value. The edit is measureFreeze's: a new root, item list
-- and item, the rest shared with the last value and frozen, as the library hands values out. The
-- encoder is the bench's JSONEncode, as a live server measures with its own.
local SliceTypes = require("../../src/core/slices/SliceTypes")
local ValuesTypes = require("./ValuesTypes")
local asTable = require("../../src/libraries/asTable")
local checkSlice = require("../../src/core/slices/checkSlice")
local containsBuffer = require("../../src/libraries/containsBuffer")
local declareSlice = require("../../src/core/slices/declareSlice")
local deepCopy = require("../../src/libraries/deepCopy")
local deepFreeze = require("../../src/libraries/deepFreeze")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local isStorable = require("../../src/libraries/isStorable")
local levelUp = require("./levelUp")
local measureBytes = require("../../src/libraries/measureBytes")
local timePerCall = require("./timePerCall")

local function anyTrue(_: unknown): boolean
    return true
end

local function measureCheck(profiles: { ValuesTypes.Profile }, rounds: number): { ValuesTypes.CheckRow }
    local rows: { ValuesTypes.CheckRow } = {}
    for _, profile in profiles do
        local base = asTable(deepCopy(profile.value)) or {}
        deepFreeze(base)
        local registry: SliceTypes.Registry = { slices = {}, order = {}, encodeJson = encodeRobloxJson }
        local entry = declareSlice(registry, { key = "profile", default = {}, validate = anyTrue, maxBytes = 4000000 })
        -- The last value, checked once: what the library holds before the edit.
        assert(checkSlice(entry, base) == nil, `{profile.name} is refused`)
        local at = 0
        local function nextEdit(): { [unknown]: unknown }
            at += 1
            local new = levelUp(base, at)
            deepFreeze(new)
            return new
        end
        table.insert(rows, {
            name = profile.name,
            bytes = measureBytes(base, encodeRobloxJson),
            full = timePerCall(rounds, nextEdit, function(new)
                assert(not containsBuffer(new) and isStorable(new), "refused")
                assert(measureBytes(new, encodeRobloxJson) <= entry.maxBytes, "too large")
            end),
            incremental = timePerCall(rounds, nextEdit, function(new)
                assert(checkSlice(entry, new) == nil, "refused")
            end),
        })
    end
    return rows
end

return measureCheck
