local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local costPatterns = require("./costPatterns")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("forty items in one trade, and a chest session committed as one trade", function(expect)
        local world = Testing.createMemoryWorld()
        local services = world.server("a")
        local players = Kura.createStore({ services = services, storeName = "mygame" })
        local worlds = Kura.createStore({ services = services, storeName = "mygameworlds" })
        local game = costPatterns(players, worlds)
        expect.truthy(players.loadAsync(USER).ok)
        expect.truthy(worlds.loadAsync("plot1").ok)
        local items: { string } = {}
        local all: { [string]: boolean } = {}
        for n = 1, 40 do
            table.insert(items, `item{n}`)
            all[`item{n}`] = true
        end
        game.bag.update(USER, function()
            return { items = table.clone(all) }
        end)

        local moved = game.putAllInChest(USER, "plot1", items)
        world.advance(5)
        expect.equal(moved.result(), { ok = true })
        expect.equal(worlds.read("plot1", game.chest), { items = all })

        local session = game.openChest(USER, "plot1")
        session.take("item1")
        session.take("item2")
        session.put("item2") -- undone before the commit
        local committed = session.commit()
        assert(committed ~= nil, "a commit")
        world.advance(5)
        expect.equal(committed.result(), { ok = true })
        expect.equal(players.read(USER, game.bag), { items = { item1 = true } })
        expect.equal(session.commit(), nil, "nothing left to commit")

        -- A pile that names an item the chest no longer holds is refused whole.
        session.take("item3")
        session.take("item1")
        local refused = session.commit()
        assert(refused ~= nil, "a commit")
        expect.equal(refused.status(), "failed")
        expect.equal(players.read(USER, game.bag), { items = { item1 = true } })
        expect.equal(world.failures, {})
    end)
end
