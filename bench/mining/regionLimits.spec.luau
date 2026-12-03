-- The limits of a region record (`docs/guides/recipes.md`, "Terrain as records"), with its blocks
-- stored as a buffer and every size taken from the bench's emulation of `JSONEncode` (base64, or
-- zstd level 1 then base64 when shorter: section 0 of the requirements). What fits, and how Kura
-- refuses a region that grows past its limit: the edit, and the trade that carries it, change
-- nothing.
local SpecTypes = require("../spec/SpecTypes")
local createMemoryWorld = require("../../src/testing/createMemoryWorld")
local createPrng = require("../sim/createPrng")
local createStore = require("../../src/core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local serializers = require("../../src/serializers/serializers")

type Region = { blocks: string }
type Bag = { items: { [string]: boolean } }

local USER = 1234567890
local REGION = "w1-r1"

-- Bytes that do not compress, drawn from a fixed seed.
local function noise(length: number): string
    local random = createPrng(5, 1)
    local bytes = buffer.create(length)
    for index = 0, length - 1 do
        buffer.writeu8(bytes, index, random.integer(0, 255))
    end
    return buffer.tostring(bytes)
end

-- A store of regions on a memory world that measures sizes as Roblox does, with its write.
local function open(maxBytes: number?)
    local world = createMemoryWorld({ encode = encodeRobloxJson })
    local services = world.server("job")
    local players = createStore({ services = services, storeName = "players" })
    local regions = createStore({ services = world.server("job"), storeName = "regions", renewSeconds = 30 })
    local transactions = createTransactions(players, { instances = { regions } })
    local region = regions.slice<<Region>>({
        key = "region",
        default = { blocks = "" },
        serializer = serializers.record({ blocks = "" }, { blocks = serializers.bytes }),
        maxBytes = maxBytes,
    })
    local bag = players.slice<<Bag>>({ key = "bag", default = { items = {} } })
    local write = region.operation({
        name = "Region.write",
        run = function(_: Region, blocks: string): (Region?, string?)
            return { blocks = blocks }, nil
        end,
    })
    local gain = bag.operation({
        name = "Bag.gain",
        run = function(data: Bag, item: string): (Bag?, string?)
            data.items[item] = true
            return data, nil
        end,
    })
    assert(players.loadAsync(USER).ok and regions.loadAsync(REGION).ok, "loaded")
    local function reasonOf(blocks: string): string?
        local moved = regions.apply(REGION, write, blocks)
        return if moved.ok then nil else moved.reason
    end
    return {
        world = world,
        players = players,
        regions = regions,
        region = region,
        bag = bag,
        write = write,
        gain = gain,
        transactions = transactions,
        reasonOf = reasonOf,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a slice with no maxBytes takes about 196 KB of bytes that do not compress", function(expect)
        local one = open(nil)
        expect.equal(one.reasonOf(noise(196000)), nil, "261 KB of JSON, under 262,144")
        expect.equal(one.reasonOf(noise(196700)), "TooLarge", "262 KB of JSON, over")
        -- Bytes that compress count by their compressed size: 3 MB of a repeated pattern fits.
        expect.equal(one.reasonOf(string.rep("\1\0\2\0\3\0\0\0", 375000)), nil, "3 MB that compress")
    end)

    spec.test("a record takes about 2.36 MB of bytes that do not compress, whatever maxBytes says", function(expect)
        local one = open(4000000)
        expect.equal(one.reasonOf(noise(2358000)), nil, "3,144,046 bytes of JSON, under 3 MiB")
        expect.equal(one.reasonOf(noise(2359300)), "TooLarge", "3,145,782 bytes of JSON, over 3 MiB")
    end)

    spec.test("a region past its maxBytes is refused, and the trade that carries it changes nothing", function(expect)
        local one = open(600000)
        expect.equal(one.reasonOf(noise(440000)), nil, "587 KB of JSON")
        local before = one.regions.read(REGION, one.region)
        local t = one.transactions
        local commit = t.transact({
            t.step(REGION, one.write, noise(460000)),
            t.step(USER, one.gain, "1001"),
        })
        one.world.advance(5)
        local result = commit.result()
        expect.equal(if result ~= nil and not result.ok then result.reason else nil, "TooLarge")
        local bag = one.players.read(USER, one.bag)
        expect.equal(if bag ~= nil then bag.items else nil, {}, "no item made")
        local after = one.regions.read(REGION, one.region)
        expect.truthy(before ~= nil and after ~= nil and before.blocks == after.blocks, "the region as it was")
    end)
end
