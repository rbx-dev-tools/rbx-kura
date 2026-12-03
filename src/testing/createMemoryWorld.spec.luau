-- The players of the memory world (requirement A8, design 31.12): each server's services carry a
-- players port a spec drives, so `bindPlayers` runs in Lune as it does on a live server.
local SpecTypes = require("../../bench/spec/SpecTypes")
local StoreTypes = require("../core/store/StoreTypes")
local bindPlayers = require("../core/store/bindPlayers")
local createCoinsGame = require("./createCoinsGame")
local createMemoryWorld = require("./createMemoryWorld")
local createStore = require("../core/store/createStore")
local createTransactions = require("../../modules/transactions/createTransactions")

local USER_ID = 1234567890
type Items = { items: { [string]: boolean } }

local MESSAGES: StoreTypes.PlayerMessages = { loadFailed = "no data", sessionLost = "moved" }

return function(spec: SpecTypes.Spec)
    spec.test("a player who joins a server is loaded by bindPlayers, and released when they leave", function(expect)
        local world = createMemoryWorld()
        local game = createCoinsGame(world, "job-a")
        bindPlayers(game.store, MESSAGES)
        local players = world.players("job-a")
        players.join(USER_ID)
        expect.truthy(players.present(USER_ID), "a visit under way")
        expect.equal(game.balance(USER_ID), 0, "loaded")
        game.store.apply(USER_ID, game.earn, 5)
        players.leave(USER_ID)
        expect.equal(game.balance(USER_ID), nil, "released")
        expect.equal(players.kicks, {})
        expect.equal(world.failures, {})
    end)

    spec.test("each server has its own players, one stage per job id", function(expect)
        local world = createMemoryWorld()
        local first = world.server("job-a")
        local again = world.server("job-a")
        expect.equal(first.players, again.players, "the same port for every services of a job id")
        world.server("job-b")
        expect.truthy(world.players("job-a") ~= world.players("job-b"), "another server, other players")
        local message = expect.fails(function()
            world.players("job-c")
        end, "a server the world never made")
        expect.equal(message, 'the world has no server "job-c": call server("job-c") first')
    end)

    spec.test("a player whose record a crashed server held is loaded once the takeover is due", function(expect)
        local world = createMemoryWorld()
        local holder = createCoinsGame(world, "job-a")
        expect.truthy(holder.store.loadAsync(USER_ID).ok, "held on job-a")
        world.stop("job-a")
        local game = createCoinsGame(world, "job-b")
        world.failNext("UpdateAsync", game.store.nameOf(USER_ID).key, "before")
        bindPlayers(game.store, MESSAGES)
        local players = world.players("job-b")
        players.join(USER_ID)
        world.advance(120)
        expect.equal(game.balance(USER_ID), 0, "taken over once the crashed holder stayed still")
        expect.equal(players.kicks, {})
    end)

    spec.test("two stores of one server share its write window and its BindToClose", function(expect)
        local world = createMemoryWorld()
        -- One call of `server` per store, as a game's spec builds two stores of one server.
        local players = createStore({ storeName = "players", services = world.server("job-a") })
        local regions = createStore({ storeName = "regions", services = world.server("job-a") })
        expect.equal(world.server("job-a").writes, world.server("job-a").writes, "one window")
        local transactions = createTransactions(players, { instances = { regions } })
        local bag = players.slice<<Items>>({ key = "bag", default = { items = {} } })
        local cells = regions.slice<<Items>>({ key = "cells", default = { items = {} } })
        local function adder(name: string): (data: Items, item: string) -> (Items?, string?)
            return function(data: Items, item: string): (Items?, string?)
                data.items[item] = true
                return data, name
            end
        end
        local gain = bag.operation({ name = "Bag.gain", run = adder("gained") })
        local dig = cells.operation({ name = "Cells.dig", run = adder("dug") })
        expect.truthy(players.loadAsync(USER_ID).ok and regions.loadAsync("w1-r1").ok, "both loaded")
        -- Distinct session ids: a trade across the two finds the reservation of each record.
        local moved = transactions.transact({
            transactions.step("w1-r1", dig, "stone"),
            transactions.step(USER_ID, gain, "stone"),
        })
        world.advance(5)
        expect.equal(moved.status(), "done")
        world.close("job-a")
        world.advance(5)
        expect.equal({ players.state(USER_ID), regions.state("w1-r1") }, { "None", "None" }, "both released")
        expect.equal(world.warnings, {})
    end)
end
