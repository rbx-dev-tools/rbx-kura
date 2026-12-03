-- The check of a two-step deployment (S3) on histories built by hand: the naive adapter, whose
-- stored value here is `{ data = <game data>, pair = <pair> }`, so each write says the pair it
-- stored the data in.
local AdapterTypes = require("../adapters/AdapterTypes")
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")
local SpecTypes = require("../spec/SpecTypes")
local WorldTypes = require("../sim/WorldTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createTemplate = require("../game/createTemplate")

local OLD, NEW = "serializer1.v1", "serializer2.v2"

local function pairAdapter(): AdapterTypes.Adapter
    local naive = adapterFactories.naive()
    local adapter = table.clone(naive)
    adapter.readStored = function(value: unknown): AdapterTypes.StoredProfile
        local fields: { [unknown]: unknown } = asTable(value) or {}
        local stored = naive.readStored(fields.data)
        local pair: { [unknown]: unknown } = asTable(fields.pair) or {}
        local serializer, version = pair.serializer, pair.version
        if type(serializer) == "number" and type(version) == "number" then
            stored.pair = { serializer = serializer, version = version }
        end
        return stored
    end
    return adapter
end

return function(spec: SpecTypes.Spec)
    local adapter = pairAdapter()

    local function tool(world: WorldTypes.World, id: string, pair: string)
        world.history.record({ kind = "tool", server = SimFormat.TOOLS_OWNER, id = id, detail = pair, result = "done" })
    end

    -- A write of the record in a pair, with `coins` (0 when nil): equal coins and pair, the same value.
    local function write(world: WorldTypes.World, serializer: number, version: number, coins: number?)
        local server = world.findServer("B") or world.addServer("B")
        local data = createTemplate()
        data.coins = coins or 0
        local value = { data = data, pair = { serializer = serializer, version = version } }
        server.getDataStore(adapter.store):SetAsync(adapter.keyOf(1001), value)
    end

    local function refused(world: WorldTypes.World)
        world.history.record({ kind = "loadFailed", server = "A", user = 1001, result = "NewerData" })
    end

    local function pairs(report: InvariantTypes.Report): number
        return countViolations(report, "S3", "above the newest one switched on")
    end

    spec.test("the newer build writing the older pair while only that pair is on breaches nothing", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            write(world, 1, 1)
            refused(world)
        end)
        expect.equal(pairs(report), 0)
        expect.equal(countViolations(report, "S3", "NewerData before"), 1)
    end)

    spec.test("a write in a pair above the newest one switched on breaches S3", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            write(world, 2, 2)
        end)
        expect.equal(pairs(report), 1)
    end)

    spec.test("once the newer pair is on, its writes and the refusals of the older build are allowed", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            tool(world, "rollOut", NEW)
            write(world, 2, 2)
            refused(world)
        end)
        expect.equal(pairs(report), 0)
        expect.equal(countViolations(report, "S3", "NewerData before"), 0)
    end)

    spec.test("after a rollback the newer pair is allowed for one bound, then breaches S3", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            tool(world, "rollOut", NEW)
            tool(world, "rollBack", NEW)
            world.sleep(10)
            write(world, 2, 2)
            world.sleep(60)
            write(world, 2, 2, 5)
            write(world, 1, 1, 5)
        end)
        expect.equal(pairs(report), 1)
        -- Records left in the newer pair may still be refused after the rollback.
        expect.equal(countViolations(report, "S3", "NewerData before"), 0)
    end)

    -- `twoStepRollout` seed 2 on kura-renew20: a record written in the newer pair while it was on,
    -- whose player stays away across the rollback. The load that takes it long after writes it back
    -- untouched (the lock write never changes the data, design 6.1), then its first save writes the
    -- older pair: no write stored a pair.
    spec.test("a record written back unchanged long after a rollback breaches nothing", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            tool(world, "rollOut", NEW)
            write(world, 2, 2, 5)
            tool(world, "rollBack", NEW)
            world.sleep(200)
            write(world, 2, 2, 5)
            write(world, 1, 1, 7)
        end)
        expect.equal(pairs(report), 0)
    end)

    spec.test("a write that keeps the newer pair but changes the data after the bound breaches S3", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            tool(world, "rollOut", OLD)
            tool(world, "rollOut", NEW)
            write(world, 2, 2, 5)
            tool(world, "rollBack", NEW)
            world.sleep(200)
            write(world, 2, 2, 6)
        end)
        expect.equal(pairs(report), 1)
    end)

    spec.test("without any pair switched on nothing is judged", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            write(world, 2, 2)
            refused(world)
        end)
        expect.equal(countViolations(report, "S3"), 0)
    end)
end
