-- The pair a save writes a slice in (design 30.5, 33.2): the newest switched pair among the pairs
-- the build can write, the newest pair otherwise, and what was written while the switches cannot
-- be read.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local declareSlice = require("./declareSlice")
local writePair = require("./writePair")

local function identity(value: unknown): unknown
    return value
end

local codec: PlayerDataTypes.AnyCodec = { encode = identity, decode = identity }

-- A slice with two codec entries and three steps; step 1 has no way back unless `allDown`.
local function registryWith(
    rollout: "atOnce" | "twoStep",
    switches: { [string]: boolean }?,
    allDown: boolean?
): (SliceTypes.Registry, SliceTypes.Entry)
    local registry: SliceTypes.Registry = { slices = {}, order = {}, rollout = rollout }
    registry.switchOn = function(name: string): boolean?
        if switches == nil then
            return nil
        end
        return switches[name] == true
    end
    local entry = declareSlice(registry, {
        key = "inventory",
        default = {},
        codec = { codec, codec },
        migrations = {
            { up = identity, down = if allDown then identity else nil },
            { up = identity, down = identity },
            { up = identity, down = identity },
        },
    })
    return registry, entry
end

return function(spec: SpecTypes.Spec)
    spec.test("atOnce writes the newest pair, whatever the switches say", function(expect)
        local registry, entry = registryWith("atOnce", { ["schema.inventory.codec1.v2"] = true })
        expect.equal(writePair(registry, entry, nil), { codec = 2, version = 3 })
    end)

    spec.test("twoStep writes the newest switched pair the build can write", function(expect)
        local registry, entry = registryWith("twoStep", {
            ["schema.inventory.codec1.v1"] = true,
            ["schema.inventory.codec1.v2"] = true,
        })
        expect.equal(writePair(registry, entry, nil), { codec = 1, version = 2 })
    end)

    spec.test("a pair below a step with no way back is never written", function(expect)
        local registry, entry = registryWith("twoStep", { ["schema.inventory.codec0.v0"] = true })
        expect.equal(writePair(registry, entry, nil), { codec = 2, version = 3 }, "step 1 has no down")
        local every, all = registryWith("twoStep", { ["schema.inventory.codec0.v0"] = true }, true)
        expect.equal(writePair(every, all, nil), { codec = 0, version = 0 })
    end)

    spec.test("no switched pair, or the newest one switched on, writes the newest pair", function(expect)
        local registry, entry = registryWith("twoStep", {})
        expect.equal(writePair(registry, entry, nil), { codec = 2, version = 3 })
        local both, entryBoth = registryWith("twoStep", {
            ["schema.inventory.codec1.v2"] = true,
            ["schema.inventory.codec2.v3"] = true,
        })
        expect.equal(writePair(both, entryBoth, nil), { codec = 2, version = 3 })
    end)

    spec.test("while the switches cannot be read, the last pair chosen, then the stored one", function(expect)
        local switches: { [string]: boolean }? = nil
        local registry, entry = registryWith("twoStep", nil)
        registry.switchOn = function(name: string): boolean?
            return if switches == nil then nil else switches[name] == true
        end
        expect.equal(writePair(registry, entry, { codec = 1, version = 2 }), { codec = 1, version = 2 }, "stored")
        expect.equal(writePair(registry, entry, { codec = 0, version = 0 }), { codec = 2, version = 3 }, "unwritable")
        expect.equal(writePair(registry, entry, nil), { codec = 2, version = 3 }, "nothing known")
        switches = { ["schema.inventory.codec1.v2"] = true }
        expect.equal(writePair(registry, entry, nil), { codec = 1, version = 2 })
        switches = nil
        expect.equal(writePair(registry, entry, { codec = 2, version = 3 }), { codec = 1, version = 2 }, "last chosen")
    end)
end
