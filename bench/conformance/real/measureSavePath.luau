-- What the save path of the core costs on a large record (requirement E7, design 23.5): each step
-- timed apart on a record of about `bytes` of JSON, one inventory slice of small items. Plain Luau
-- over the encoder and the clock it is given, so the same measure runs in Lune on the bench's
-- emulation of JSONEncode, in Studio and on a real server.
--
-- The steps, each the fastest of `ROUNDS` rounds, in milliseconds:
--   validate       the stored form of the changed slice checked before it is sent (encodeSlices)
--   sizeChanged    the size of the record when its slice changed: one JSONEncode of that slice
--   sizeRenewal    the size of the record when nothing changed: the shell alone
--   encodeWhole    JSONEncode of the whole record, which the core never does
--   estimate       the size of the slice with no encoder, as an edit computes it
--   copy, freeze   a deep copy of the slice, and its deep freeze
--
-- `wait` is called between rounds: a script that runs ten seconds without yielding is stopped.
local SliceTypes = require("../../../src/core/slices/SliceTypes")
local deepCopy = require("../../../src/libraries/deepCopy")
local deepFreeze = require("../../../src/libraries/deepFreeze")
local estimateBytes = require("../../../src/libraries/estimateBytes")
local recordBytes = require("../../../src/core/record/recordBytes")
local validateSerialized = require("../../../src/core/slices/validateSerialized")

local ROUNDS = 5
-- What one item takes in the JSON of the slice, about.
local ITEM_BYTES = 105

type Item = { id: string, level: number, durability: number, traits: { string }, equipped: boolean }

local function buildInventory(bytes: number): { [string]: Item }
    local items: { [string]: Item } = {}
    for index = 1, math.floor(bytes / ITEM_BYTES) do
        items[string.format("item-%06d", index)] = {
            id = string.format("sword-%04d", index % 977),
            level = index % 100,
            durability = (index * 7919 % 1000) / 10,
            traits = { "sharp", "rare" },
            equipped = index % 9 == 0,
        }
    end
    return items
end

local function measureSavePath(
    encode: (value: unknown) -> string,
    clock: () -> number,
    wait: () -> (),
    bytes: number
): { [string]: number }
    local inventory = buildInventory(bytes)
    local record: { [string]: unknown } = {
        format = 2,
        data = { inventory = inventory, coins = { balance = 1234 } },
        meta = {
            owner = { sessionId = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20#12", epoch = 3, renewCount = 41 },
            lastSession = { session = "8f14e45f-ceea-467f-a2b1-6c3d1a9e7b20#12", revision = 41 },
        },
    }
    local known: { [string]: SliceTypes.StoredForm } = {
        inventory = { live = inventory, stored = inventory, pair = { serializer = 0, version = 0 } },
    }
    recordBytes(record, known, encode)

    local function timed(step: () -> ()): number
        local fastest = math.huge
        for _ = 1, ROUNDS do
            local started = clock()
            step()
            fastest = math.min(fastest, (clock() - started) * 1000)
            wait()
        end
        return fastest
    end

    local measured: { [string]: number } = {
        recordBytes = #encode(record),
        items = math.floor(bytes / ITEM_BYTES),
    }
    measured.validate = timed(function()
        validateSerialized(inventory)
    end)
    measured.sizeChanged = timed(function()
        recordBytes(record, {
            inventory = { live = inventory, stored = inventory, pair = { serializer = 0, version = 0 } },
        }, encode)
    end)
    measured.sizeRenewal = timed(function()
        recordBytes(record, known, encode)
    end)
    measured.encodeWhole = timed(function()
        encode(record)
    end)
    measured.estimate = timed(function()
        estimateBytes(inventory)
    end)
    local copies: { unknown } = {}
    measured.copy = timed(function()
        table.insert(copies, deepCopy(inventory))
    end)
    local next = 0
    measured.freeze = timed(function()
        next += 1
        deepFreeze(copies[next])
    end)
    return measured
end

return measureSavePath
