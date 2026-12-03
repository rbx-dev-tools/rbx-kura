local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local testStore = require("./testStore")

local ALICE = 1234567890
local TEST_PLACE, LIVE_PLACE = 1234567890, 1234567891

type Coins = { balance: number }

return function(spec: SpecTypes.Spec)
    spec.test("Studio and the test place name their own stores, apart from the live game's", function(expect)
        local world = Testing.createMemoryWorld()
        local count = 0
        -- A server of the world as the script sees Roblox: the place it runs on, and Studio or not.
        local function start(placeId: number, studio: boolean): (Kura.Store, Kura.Slice<Coins>)
            count += 1
            local services = world.server(`server-{count}`)
            local library = table.clone(Kura)
            library.createStore = function(config: Kura.Config): Kura.Store
                local given = table.clone(config)
                given.services = services
                return Kura.createStore(given)
            end
            local runService = {
                IsStudio = function(_: unknown): boolean
                    return studio
                end,
            }
            local game = {
                PlaceId = placeId,
                GetService = function(_: unknown, name: string): unknown
                    return if name == "RunService" then runService else {}
                end,
            }
            local store = testStore(game, library)
            local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0 } })
            return store, coins
        end
        local function visit(placeId: number, studio: boolean, earned: number): number?
            local store, coins = start(placeId, studio)
            local loaded = store.loadAsync(ALICE)
            expect.truthy(loaded.ok)
            local before = store.read(ALICE, coins)
            coins.update(ALICE, function(data)
                return { balance = data.balance + earned }
            end)
            if loaded.ok then
                store.releaseAsync(loaded.value)
            end
            return if before then before.balance else nil
        end
        expect.equal(visit(LIVE_PLACE, false, 10), 0)
        expect.equal(visit(LIVE_PLACE, false, 10), 10, "the live game keeps its data")
        expect.equal(visit(LIVE_PLACE, true, 5), 0, "Studio reads another store")
        expect.equal(visit(TEST_PLACE, false, 7), 0, "the test place reads another store")
        expect.equal(visit(TEST_PLACE, false, 7), 7, "and keeps its own data")
        expect.equal(visit(LIVE_PLACE, false, 10), 20, "the live data is untouched")
        expect.equal(world.failures, {})
    end)
end
