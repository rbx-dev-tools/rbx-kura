-- Requirement N4, scenario "isolated tester": a player the configuration isolates gets a profile of
-- their own (another key under the same user id, or a fresh data version), with no code change, and
-- the modules find that record through `recordOf` and `sessionOf` like any other.
local Kura = require("../..")
local NamingTypes = require("./NamingTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local Testing = require("../../testing")
local asTable = require("../../libraries/asTable")
local readRecord = require("../record/readRecord")

local PLAYER, FRESH = 1234567890, 1234567891

type Coins = { balance: number }

local function storedBalance(world: Testing.MemoryWorld, storeName: string, key: string): number?
    local record = readRecord(world.stored(storeName, key))
    local coins = if record ~= nil then asTable(record.data.coins) else nil
    local balance = if coins ~= nil then coins.balance else nil
    return if type(balance) == "number" then balance else nil
end

return function(spec: SpecTypes.Spec)
    spec.test("an isolated tester gets a profile of their own, by configuration alone", function(expect)
        local testers: { [number]: NamingTypes.Override } = {
            [FRESH] = { tester = "fresh" },
        }
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({
            services = world.server("server-a"),
            storeName = "mygame",
            testers = testers,
        })
        local noCoins: Coins = { balance = 0 }
        local coins = store.slice({ key = "coins", default = noCoins })
        for index, userId in { PLAYER, FRESH } do
            expect.truthy(store.loadAsync(userId).ok, `{userId} loaded`)
            coins.update(userId, function(data: Coins): Coins
                return { balance = data.balance + index }
            end)
            expect.equal(store.saveAsync(userId), "Saved")
        end

        expect.equal(store.nameOf(PLAYER), { store = "mygame", key = "u1234567890" })
        expect.equal(store.nameOf(FRESH), { store = "mygame", key = "u1234567891.tfresh" })
        expect.equal(storedBalance(world, "mygame", "u1234567890"), 1)
        expect.equal(storedBalance(world, "mygame", "u1234567891.tfresh"), 2)
        expect.equal(storedBalance(world, "mygame", "u1234567891"), nil, "the usual profile untouched")

        -- A module names records through the host: an isolated record is found where it lives.
        local host = store.host
        for _, userId in { PLAYER, FRESH } do
            local record = host.recordOf(userId)
            expect.equal(host.locate(record), store.nameOf(userId), `{userId} located`)
            expect.truthy(host.sessionOf(record), `{userId} held`)
        end
    end)

    spec.test("a tester override that is not one is refused at start", function(expect)
        local world = Testing.createMemoryWorld()
        expect.fails(function()
            Kura.createStore({
                services = world.server("server-a"),
                storeName = "mygame",
                testers = { [PLAYER] = { tester = "" } },
            })
        end)
        expect.fails(function()
            Kura.createStore({
                services = world.server("server-b"),
                storeName = "mygame",
                testers = { [PLAYER] = { tester = "has.dot" } },
            }).nameOf(PLAYER)
        end)
    end)
end
