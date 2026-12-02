local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local declareCoins = require("./coins")
local repairCorrupt = require("./repairCorrupt")

local USER, OTHER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("a corrupt record is reported, repaired by an admin, and another one erased", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local game = declareCoins(playerData)
        local reports: { string } = {}
        repairCorrupt.watchCorrupt(playerData, function(message)
            table.insert(reports, message)
        end)
        local loaded = playerData.loadAsync(USER)
        assert(loaded.ok, "loaded")
        playerData.apply(USER, game.earn, 30)
        expect.equal(playerData.releaseAsync(loaded.value), "Saved")

        -- A tool outside the library breaks the slice: its balance becomes a table with mixed keys.
        local name = playerData.nameOf(USER)
        local stored: { [unknown]: unknown } = asTable(world.stored(name.store, name.key)) or {}
        local data: { [unknown]: unknown } = asTable(stored.data) or {}
        data.coins = { balance = { 30, unit = "coins" } }
        world.put(name.store, name.key, stored)
        local refused = playerData.loadAsync(USER)
        expect.equal(if refused.ok then "ok" else refused.reason, "Corrupt")
        expect.equal(#reports, 1, "reported once")

        local answer = repairCorrupt.repairPlayer(playerData, USER, function(raw)
            local record: { [unknown]: unknown } = asTable(raw) or {}
            local slices: { [unknown]: unknown } = asTable(record.data) or {}
            slices.coins = { balance = 30 }
            return record
        end)
        expect.equal(answer, "Restored.")
        local again = playerData.loadAsync(USER)
        expect.truthy(again.ok, "the repaired record loads")
        expect.equal(playerData.read(USER, game.coins), { balance = 30 })

        local other = playerData.nameOf(OTHER)
        world.put(other.store, other.key, "garbage")
        expect.equal(playerData.loadAsync(OTHER).ok, false)
        expect.equal(
            repairCorrupt.repairPlayer(playerData, OTHER, function()
                return nil
            end),
            "Erased."
        )
        expect.equal(world.stored(other.store, other.key), nil, "the record is gone")
        expect.equal(
            repairCorrupt.repairPlayer(playerData, OTHER, function(raw)
                return raw
            end),
            "No copy in quarantine.",
            "and its copy"
        )
    end)
end
