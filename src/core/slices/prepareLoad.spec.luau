-- What a load makes of a stored record (design 10, 30.3): decoding with the stored serializer entry,
-- the steps above the stored version, filling, refusals.
local RecordTypes = require("../record/RecordTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareRetired = require("./declareRetired")
local declareSlice = require("./declareSlice")
local encodeSlices = require("./encodeSlices")
local prepareLoad = require("./prepareLoad")

-- The kinds of invalid UTF-8 the conformance suite writes on the real service (requirements,
-- section 0): `JSONDecode` keeps such bytes, so a stored record can hold them.
local INVALID_UTF8 = {
    { name = "lone continuation byte", bytes = "\x80" },
    { name = "truncated 2-byte sequence", bytes = "\xC3" },
    { name = "truncated 3-byte sequence", bytes = "\xE2\x82" },
    { name = "overlong slash in 2 bytes", bytes = "\xC0\xAF" },
    { name = "overlong slash in 3 bytes", bytes = "\xE0\x80\xAF" },
    { name = "encoded surrogate D800", bytes = "\xED\xA0\x80" },
    { name = "encoded surrogate DFFF", bytes = "\xED\xBF\xBF" },
    { name = "code point above U+10FFFF", bytes = "\xF4\x90\x80\x80" },
    { name = "5-byte form", bytes = "\xF8\x88\x80\x80\x80" },
    { name = "byte FF", bytes = "\xFF" },
}

local function recordWith(
    data: { [string]: unknown },
    versions: { [string]: number }?,
    serializers: { [string]: number }?
): RecordTypes.Record
    return {
        format = 2,
        data = data,
        meta = { owner = { epoch = 1, renewCount = 0 }, versions = versions, serializers = serializers },
        zones = {},
    }
end

-- A registry with one slice of coins that went from a number to a table, then gained a field.
local function registry(failing: boolean): SliceTypes.Registry
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    declareSlice(slices, {
        key = "coins",
        default = { balance = 0, gems = 0 },
        studio = { balance = 10000, gems = 50 },
        migrations = {
            {
                up = function(old: unknown): unknown
                    if failing then
                        error("boom")
                    end
                    return { balance = old }
                end,
            },
        },
    })
    declareSlice(slices, { key = "settings", default = { music = true } })
    return slices
end

return function(spec: SpecTypes.Spec)
    spec.test("a new player starts from the defaults, or from `studio` in Studio", function(expect)
        local prepared = prepareLoad(registry(false), recordWith({}), false)
        expect.equal(prepared.ok, true)
        expect.equal(prepared.data, { coins = { balance = 0, gems = 0 }, settings = { music = true } })
        expect.equal(prepared.versions, { coins = 1, settings = 0 }, "a fresh slice is at its last version")
        expect.equal(prepared.serializers, { coins = 0, settings = 0 })
        expect.equal(prepared.migrated, {}, "and runs no step")
        local inStudio = prepareLoad(registry(false), recordWith({}), true)
        expect.equal(inStudio.data.coins, { balance = 10000, gems = 50 })
    end)

    spec.test("a stored slice is migrated on a copy, then filled from the default", function(expect)
        local stored = recordWith({ coins = 120, seasonPass = { tier = 3 } })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.data.coins, { balance = 120, gems = 0 })
        expect.equal(prepared.versions.coins, 1)
        expect.equal(prepared.migrated, { "coins" })
        expect.equal(prepared.data.seasonPass, nil, "a slice this build does not declare is not looked at")
        expect.equal(stored.data.coins, 120, "the record is untouched")
    end)

    spec.test("a step at or under the stored version does not run again", function(expect)
        local stored = recordWith({ coins = { balance = 7 } }, { coins = 1 })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.data.coins, { balance = 7, gems = 0 })
        expect.equal(prepared.versions.coins, 1)
        expect.equal(prepared.migrated, {})
    end)

    spec.test("a version above the lists of this build refuses the load: NewerData", function(expect)
        local stored = recordWith({ coins = { balance = 7 } }, { coins = 2 })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "NewerData")
        expect.truthy(string.find(prepared.detail or "", "migration version 2", 1, true) ~= nil, prepared.detail)
        local encoded =
            prepareLoad(registry(false), recordWith({ coins = { balance = 7 } }, { coins = 1 }, { coins = 1 }), false)
        expect.equal(encoded.reason, "NewerData", "a serializer version above a slice with no serializer")
        expect.truthy(string.find(encoded.detail or "", "serializer version 1", 1, true) ~= nil, encoded.detail)
        local foreign = recordWith({}, { seasonPass = 4 }, { seasonPass = 2 })
        expect.equal(prepareLoad(registry(false), foreign, false).ok, true, "of a slice of another place: ignored")
    end)

    spec.test("a failing migration refuses the load: MigrationFailed", function(expect)
        local prepared = prepareLoad(registry(true), recordWith({ coins = 120 }), false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "MigrationFailed")
    end)

    spec.test("a slice that does not validate refuses the load and is never reset: Corrupt", function(expect)
        local stored = recordWith({ coins = { balance = "many" } }, { coins = 1 })
        local prepared = prepareLoad(registry(false), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "Corrupt")
        local kept = asTable(stored.data.coins)
        expect.equal(if kept then kept.balance else nil, "many")
    end)

    spec.test("a decoder or a validator that raises refuses the load with its error and stack", function(expect)
        -- Armed after the declaration, which checks the default.
        local armed = false
        local function raises(value: unknown): any
            if armed then
                error("broken by the game")
            end
            return if type(value) == "table" then value else true
        end
        local function same(value: unknown): unknown
            return value
        end
        -- Stored by the serializer for the first, as it is for the second.
        local definitions: { SliceTypes.Definition } = {
            { key = "notes", default = { text = "" }, serializer = { serialize = same, deserialize = raises } },
            { key = "notes", default = { text = "" }, validate = raises },
        }
        for _, definition in definitions do
            local slices: SliceTypes.Registry = { slices = {}, order = {} }
            armed = false
            declareSlice(slices, definition)
            armed = true
            local serializers = if definition.serializer ~= nil then { notes = 1 } else nil
            local prepared = prepareLoad(slices, recordWith({ notes = { text = "a" } }, nil, serializers), false)
            expect.equal(prepared.reason, "Corrupt")
            local detail = prepared.detail or ""
            expect.truthy(string.find(detail, "broken by the game", 1, true), detail)
            expect.truthy(string.find(detail, "\n", 1, true), `a stack follows: {detail}`)
        end
    end)

    spec.test("a stored buffer that would reach a live value refuses the load, unless migrated", function(expect)
        local function anything(_: unknown): boolean
            return true
        end
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, { key = "blob", default = { data = "" }, validate = anything })
        local stored = recordWith({ blob = { data = buffer.fromstring("\0\255") } })
        local prepared = prepareLoad(slices, stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "Corrupt")

        local migrated: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(migrated, {
            key = "blob",
            default = { data = "" },
            validate = anything,
            -- As `serializers.bytes` does: the bytes live in a string and are stored as a buffer, so the
            -- live value, which is not UTF-8, is one the next save can write.
            serializer = {
                serialize = function(value: unknown): unknown
                    local fields = asTable(value)
                    local data = if fields then fields.data else nil
                    return { data = if type(data) == "string" then buffer.fromstring(data) else data }
                end,
                deserialize = function(held: unknown): unknown
                    return held
                end,
            },
            migrations = {
                {
                    up = function(old: unknown): unknown
                        local fields = asTable(old)
                        local data = if fields then fields.data else nil
                        return { data = if type(data) == "buffer" then buffer.tostring(data) else data }
                    end,
                },
            },
        })
        local fixed = prepareLoad(migrated, stored, false)
        expect.equal(fixed.ok, true)
        -- The bytes are not UTF-8, which the text of `expect.equal` refuses: compared as strings.
        local blob = asTable(fixed.data.blob)
        expect.equal(blob and blob.data, "\0\255")
    end)

    spec.test("each kind of invalid UTF-8 in a stored record refuses the load: Corrupt, slice named", function(expect)
        for _, kind in INVALID_UTF8 do
            local stored = recordWith({ coins = { balance = 5 }, settings = { name = `a{kind.bytes}z` } })
            local prepared = prepareLoad(registry(false), stored, false)
            expect.equal(prepared.reason, "Corrupt", kind.name)
            local detail = prepared.detail or ""
            expect.truthy(string.find(detail, 'slice "settings"', 1, true) ~= nil, kind.name)
            expect.truthy(string.find(detail, "name: a string that is not valid UTF-8", 1, true) ~= nil, kind.name)
        end
    end)

    spec.test("each refused shape in a stored record refuses the load before any serializer runs", function(expect)
        local decoded = 0
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "bag",
            default = { items = {} },
            serializer = {
                serialize = function(value: unknown): unknown
                    return value
                end,
                deserialize = function(stored: unknown): unknown
                    decoded += 1
                    return stored
                end,
            },
        })
        local deep: unknown = true
        for _ = 1, SliceFormat.MAX_DEPTH + 1 do
            deep = { inner = deep }
        end
        local shapes: { { name: string, value: unknown, says: string } } = {
            { name = "holes", value = { items = { [1] = "a", [3] = "c" } }, says = "items: an array with holes" },
            { name = "mixed keys", value = { items = { "a", name = "b" } }, says = "items: a table that mixes" },
            { name = "a key not UTF-8", value = { items = { ["\xFF"] = true } }, says = "items: a key that is not" },
            { name = "too deep", value = { items = deep }, says = "nested deeper than" },
        }
        for _, shape in shapes do
            local prepared = prepareLoad(slices, recordWith({ bag = shape.value }, nil, { bag = 1 }), false)
            expect.equal(prepared.reason, "Corrupt", shape.name)
            expect.truthy(string.find(prepared.detail or "", shape.says, 1, true) ~= nil, shape.name)
        end
        expect.equal(decoded, 0, "the serializer never saw a refused form")
    end)

    spec.test("a decoded value a data store would refuse is caught after the serializer", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "name",
            default = { text = "" },
            validate = function(): boolean
                return true
            end,
            serializer = {
                serialize = function(value: unknown): unknown
                    return value
                end,
                -- A serializer that turns stored bytes into a string the next save could not write.
                deserialize = function(stored: unknown): unknown
                    local fields = asTable(stored)
                    return { text = (if fields then tostring(fields.hex) else "") .. "\xC3" }
                end,
            },
        })
        local prepared = prepareLoad(slices, recordWith({ name = { hex = "41" } }, nil, { name = 1 }), false)
        expect.equal(prepared.reason, "Corrupt")
        expect.truthy(
            string.find(prepared.detail or "", "once decoded, a string that is not valid UTF-8", 1, true) ~= nil
        )
    end)

    spec.test("the validator of the slice checks the last step: MigrationFailed, the step named", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "coins",
            default = { balance = 0 },
            migrations = {
                {
                    label = "toTable",
                    up = function(old: unknown): unknown
                        return { balance = tostring(old) }
                    end,
                },
            },
        })
        local stored = recordWith({ coins = 12 })
        local prepared = prepareLoad(slices, stored, false)
        expect.equal(prepared.reason, "MigrationFailed")
        expect.truthy(
            string.find(
                prepared.detail or "",
                `slice "coins" step 1 ("toTable"): the slice's validator refuses`,
                1,
                true
            ) ~= nil
        )
        expect.equal(stored.data.coins, 12, "the record is untouched")
    end)

    spec.test("a slice stored by serializer 1 of 3 decodes with the first and is written by the third", function(expect)
        -- A spawn point: a map, then an array, then whole centimetres in an array (design 30.2).
        local function point(x: unknown, y: unknown): { x: number, y: number }
            return { x = if type(x) == "number" then x else 0, y = if type(y) == "number" then y else 0 }
        end
        local decoded: { number } = {}
        local asMap: SliceTypes.Serializer = {
            serialize = function(value: unknown): unknown
                return value
            end,
            deserialize = function(stored: unknown): unknown
                table.insert(decoded, 1)
                local fields: { [unknown]: unknown } = asTable(stored) or {}
                return point(fields.x, fields.y)
            end,
        }
        local asArray: SliceTypes.Serializer = {
            serialize = function(value: unknown): unknown
                local fields: { [unknown]: unknown } = asTable(value) or {}
                return { fields.x, fields.y }
            end,
            deserialize = function(stored: unknown): unknown
                table.insert(decoded, 2)
                local fields: { [unknown]: unknown } = asTable(stored) or {}
                return point(fields[1], fields[2])
            end,
        }
        local asCentimetres: SliceTypes.Serializer = {
            serialize = function(value: unknown): unknown
                local fields: { [unknown]: unknown } = asTable(value) or {}
                local x, y = fields.x, fields.y
                return { if type(x) == "number" then x * 100 else 0, if type(y) == "number" then y * 100 else 0 }
            end,
            deserialize = function(stored: unknown): unknown
                table.insert(decoded, 3)
                local fields: { [unknown]: unknown } = asTable(stored) or {}
                local x, y = fields[1], fields[2]
                return point(if type(x) == "number" then x / 100 else 0, if type(y) == "number" then y / 100 else 0)
            end,
        }
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(
            slices,
            { key = "home", default = { x = 0, y = 0 }, serializer = { asMap, asArray, asCentimetres } }
        )
        table.clear(decoded)
        local prepared = prepareLoad(slices, recordWith({ home = { x = 10, y = 5 } }, nil, { home = 1 }), false)
        expect.equal(prepared.ok, true)
        expect.equal(decoded, { 1 }, "the entry that wrote the stored form decodes it")
        expect.equal(prepared.data.home, { x = 10, y = 5 })
        expect.equal(prepared.serializers.home, 3, "the next save writes with the last entry")
        local stored = encodeSlices(slices, prepared.data, {})
        expect.equal(stored.home, { 1000, 500 })

        table.clear(decoded)
        local again = prepareLoad(slices, recordWith({ home = { 1000, 500 } }, nil, { home = 3 }), false)
        expect.equal(decoded, { 3 })
        expect.equal(again.data.home, { x = 10, y = 5 })
        local newer = prepareLoad(slices, recordWith({ home = { 1000, 500 } }, nil, { home = 4 }), false)
        expect.equal(newer.reason, "NewerData", "a serializer version above the list")
    end)

    spec.test("a record of one kind runs the steps of its own slices only (N7)", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "coins",
            default = 0,
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return old
                    end,
                },
            },
        })
        declareRetired(slices, { key = "slotGold", kind = "slot" }, nil)
        declareSlice(slices, {
            key = "slotCoins",
            kind = "slot",
            default = 0,
            migrations = {
                {
                    reads = { slotGold = SliceFormat.RETIRED_LABEL },
                    move = function(_old: unknown, sources: { [string]: unknown }): unknown
                        return sources.slotGold
                    end,
                },
            },
        })
        local slot = prepareLoad(slices, recordWith({ slotGold = 40 }, { coins = 9 }), false, "slot")
        expect.equal(slot.ok, true, slot.detail)
        expect.equal(slot.data, { slotCoins = 40 }, "the move of the slot runs, the profile slice is not filled")
        expect.equal(slot.versions, { slotGold = 1, slotCoins = 1 }, "numbers of the slot's slices only")
        expect.equal(slot.removed, { "slotGold" })
        local player = prepareLoad(slices, recordWith({ coins = 3 }), false, "player")
        expect.equal(player.ok, true, player.detail)
        expect.equal(player.data, { coins = 3 })
        expect.equal(player.versions, { coins = 1 })
        expect.equal(player.removed, nil, "a retired slot slice is not removed from a profile")
        local tool = prepareLoad(slices, recordWith({ slotGold = 40 }, { coins = 9 }), false)
        expect.equal(tool.reason, "NewerData", "with no kind, every slice is looked at")
    end)
end
