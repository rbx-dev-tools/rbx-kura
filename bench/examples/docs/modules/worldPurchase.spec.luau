local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local worldPurchase = require("./worldPurchase")

local USER = 1234567890
local WORLD = "plot1"
local PRODUCT = 1234567890

type Game = typeof(worldPurchase(Kura.createStore({ storeName = "type" }), Kura.createStore({ storeName = "typew" })))
type Server = { players: Kura.Store, worlds: Kura.Store, game: Game }

local function serverOf(world: Testing.MemoryWorld, jobId: string): Server
    local services = world.server(jobId)
    local players = Kura.createStore({ services = services, storeName = "mygame" })
    local worlds = Kura.createStore({ services = services, storeName = "mygameworlds" })
    return { players = players, worlds = worlds, game = worldPurchase(players, worlds) }
end

-- The data of one slice of a stored record.
local function storedSlice(world: Testing.MemoryWorld, store: string, key: string, slice: string): unknown
    local record: { [unknown]: unknown } = asTable(world.stored(store, key)) or {}
    local data: { [unknown]: unknown } = asTable(record.data) or {}
    return data[slice]
end

local function buy(server: Server, purchaseId: string): string
    return server.game.receipts.processAsync({ PurchaseId = purchaseId, PlayerId = USER, ProductId = PRODUCT })
end

return function(spec: SpecTypes.Spec)
    spec.test("the world is held here: the voucher is saved with the receipt, then spent once", function(expect)
        local world = Testing.createMemoryWorld()
        local server = serverOf(world, "a")
        expect.truthy(server.players.loadAsync(USER).ok)
        expect.truthy(server.worlds.loadAsync(WORLD).ok)
        expect.equal(server.game.aimAsync(USER, WORLD), "Saved")

        expect.equal(buy(server, "p1"), "PurchaseGranted")
        -- The grant wrote the buyer's record only: the voucher is saved, the world untouched.
        expect.equal(storedSlice(world, "mygame", "u1234567890", "vouchers"), { aim = WORLD, held = { p1 = WORLD } })
        expect.equal(storedSlice(world, "mygameworlds.world", "w" .. WORLD, "boosts"), nil)

        server.game.redeem(USER, WORLD)
        world.advance(5)
        expect.equal(server.worlds.read(WORLD, server.game.boosts), { level = 1 })
        expect.equal(server.players.read(USER, server.game.vouchers), { aim = WORLD, held = {} })

        -- Roblox presents the receipt again: granted, nothing more; a second redeem finds nothing.
        expect.equal(buy(server, "p1"), "PurchaseGranted")
        server.game.redeem(USER, WORLD)
        world.advance(5)
        expect.equal(server.worlds.read(WORLD, server.game.boosts), { level = 1 })
        expect.equal(world.failures, {})
    end)

    spec.test("bought from a lobby: the vouchers wait, and are spent on the server of the world", function(expect)
        local world = Testing.createMemoryWorld()
        local lobby = serverOf(world, "lobby")
        local host = serverOf(world, "host")
        expect.truthy(host.worlds.loadAsync(WORLD).ok)
        expect.truthy(lobby.players.loadAsync(USER).ok)
        expect.equal(lobby.game.aimAsync(USER, WORLD), "Saved")
        expect.equal(buy(lobby, "p1"), "PurchaseGranted")
        expect.equal(buy(lobby, "p2"), "PurchaseGranted")
        -- No world here: nothing to spend it on.
        lobby.game.redeem(USER, WORLD)
        world.advance(5)
        expect.equal(lobby.players.read(USER, lobby.game.vouchers), { aim = WORLD, held = { p1 = WORLD, p2 = WORLD } })

        -- The buyer goes to the world's server.
        local session = lobby.players.sessionOf(USER)
        if session ~= nil then
            expect.equal(lobby.players.releaseAsync(session), "Saved")
        end
        expect.truthy(host.players.loadAsync(USER).ok)
        expect.equal(buy(host, "p1"), "PurchaseGranted", "presented again on another server")
        host.game.redeem(USER, WORLD)
        world.advance(5)
        expect.equal(host.worlds.read(WORLD, host.game.boosts), { level = 2 }, "both vouchers in one trade")
        expect.equal(host.players.read(USER, host.game.vouchers), { aim = WORLD, held = {} })
        expect.equal(world.failures, {})
    end)

    spec.test("a second purchase during a spend: granted once, the spend still applied once", function(expect)
        local world = Testing.createMemoryWorld()
        local server = serverOf(world, "a")
        expect.truthy(server.players.loadAsync(USER).ok)
        expect.truthy(server.worlds.loadAsync(WORLD).ok)
        expect.equal(server.game.aimAsync(USER, WORLD), "Saved")
        expect.equal(buy(server, "p1"), "PurchaseGranted")
        server.game.redeem(USER, WORLD)
        -- While the trade holds the vouchers, a grant is refused (NotProcessedYet) and Roblox asks
        -- again; once it is decided, the grant goes through. Either way, once.
        local answers = { buy(server, "p2") }
        while answers[#answers] ~= "PurchaseGranted" and #answers < 5 do
            world.advance(5)
            table.insert(answers, buy(server, "p2"))
        end
        world.advance(5)
        expect.equal(answers[#answers], "PurchaseGranted")
        expect.equal(server.worlds.read(WORLD, server.game.boosts), { level = 1 })
        expect.equal(server.players.read(USER, server.game.vouchers), { aim = WORLD, held = { p2 = WORLD } })
        expect.equal(world.failures, {})
    end)
end
