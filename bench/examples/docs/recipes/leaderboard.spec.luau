local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareCoins = require("./coins")
local leaderboard = require("./leaderboard")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("the latest balance is written once per flush", function(expect)
        local world = Testing.createMemoryWorld()
        local store = Kura.createStore({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local shared = declareCoins(store)
        local written: { string } = {}
        local board = {
            SetAsync = function(_: unknown, key: string, value: number)
                table.insert(written, `{key}={value}`)
            end,
        }
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    GetOrderedDataStore = function(_: unknown, _: string)
                        return board
                    end,
                }
            end,
        }
        -- The recipe's loop, held at each wait until the spec resumes it.
        local loop: thread? = nil
        local task = {
            spawn = function(fn: () -> ())
                local started = coroutine.create(fn)
                loop = started
                coroutine.resume(started)
            end,
            wait = function()
                coroutine.yield()
            end,
        }
        leaderboard(store, game, task)
        expect.truthy(store.loadAsync(USER).ok)
        store.apply(USER, shared.earn, 10)
        store.apply(USER, shared.earn, 15)
        if loop ~= nil then
            coroutine.resume(loop)
            coroutine.resume(loop)
        end
        expect.equal(written, { `{USER}=25` })
        expect.equal(world.failures, {})
    end)
end
