-- Requirement N4, scenario "isolated tester": a player the configuration isolates gets a profile of
-- their own (another key under the same user id, or a fresh data version), with no code change, and
-- the modules find that record through `recordOf` and `sessionOf` like any other.
local NamingTypes = require("./NamingTypes")
local PlayerData = require("../..")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")
local asTable = require("../../libraries/asTable")
local readRecord = require("../record/readRecord")

local PLAYER, FRESH, NEXT_VERSION = 1234567890, 1234567891, 1234567892

type Coins = { balance: number }

local function storedBalance(world: Testing.MemoryWorld, store: string, key: string): number?
    local record = readRecord(world.stored(store, key))
    local coins = if record ~= nil then asTable(record.data.coins) else nil
    local balance = if coins ~= nil then coins.balance else nil
    return if type(balance) == "number" then balance else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("an isolated tester gets a profile of their own, by configuration alone", function(expect)
        local testers: { [number]: NamingTypes.Override } = {
            [FRESH] = { tester = "fresh" },
            [NEXT_VERSION] = { dataVersion = 2 },
        }
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({
            services = world.server("server-a"),
            game = "mygame",
            dataVersion = 1,
            environment = "test",
            testers = testers,
        })
        local noCoins: Coins = { balance = 0 }
        local coins = playerData.slice({ key = "coins", default = noCoins })
        for index, userId in { PLAYER, FRESH, NEXT_VERSION } do
            expect.truthy(playerData.loadAsync(userId).ok, `{userId} loaded`)
            coins.update(userId, function(data: Coins): Coins
                return { balance = data.balance + index }
            end)
            expect.equal(playerData.saveAsync(userId), "Saved")
        end

        expect.equal(playerData.nameOf(PLAYER), { store = "mygame.player.test.v1", key = "u1234567890" })
        expect.equal(playerData.nameOf(FRESH), { store = "mygame.player.test.v1", key = "u1234567891.tfresh" })
        expect.equal(playerData.nameOf(NEXT_VERSION), { store = "mygame.player.test.v2", key = "u1234567892" })
        expect.equal(storedBalance(world, "mygame.player.test.v1", "u1234567890"), 1)
        expect.equal(storedBalance(world, "mygame.player.test.v1", "u1234567891.tfresh"), 2)
        expect.equal(storedBalance(world, "mygame.player.test.v1", "u1234567891"), nil, "the usual profile untouched")
        expect.equal(storedBalance(world, "mygame.player.test.v2", "u1234567892"), 3)
        expect.equal(storedBalance(world, "mygame.player.test.v1", "u1234567892"), nil)

        -- A module names records through the host: an isolated record is found where it lives.
        local host = playerData.host
        for _, userId in { PLAYER, FRESH, NEXT_VERSION } do
            local record = host.recordOf(userId)
            expect.equal(host.locate(record), playerData.nameOf(userId), `{userId} located`)
            expect.truthy(host.sessionOf(record), `{userId} held`)
        end
    end)

    spec.test("a tester override that is not one is refused at start", function(expect)
        local world = Testing.createMemoryWorld()
        expect.fails(function()
            PlayerData.createPlayerData({
                services = world.server("server-a"),
                game = "mygame",
                dataVersion = 1,
                environment = "test",
                testers = { [PLAYER] = {} },
            })
        end)
        expect.fails(function()
            PlayerData.createPlayerData({
                services = world.server("server-b"),
                game = "mygame",
                dataVersion = 1,
                environment = "test",
                testers = { [PLAYER] = { tester = "has.dot" } },
            }).nameOf(PLAYER)
        end)
    end)
end
