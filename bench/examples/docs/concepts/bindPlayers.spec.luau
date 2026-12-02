local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local asTable = require("../../../../src/libraries/asTable")
local bindPlayers = require("./bindPlayers")

local USER = 1234567890

return function(spec: SpecTypes.Spec)
    spec.test("a player who joins is held, one who leaves is saved and let go", function(expect)
        local world = Testing.createMemoryWorld()
        -- The library as the page's script finds it, with the engine of a server of the world.
        local library = table.clone(Kura)
        library.createStore = function(config: Kura.Config): Kura.Store
            local given = table.clone(config)
            given.services = world.server("server-a")
            return Kura.createStore(given)
        end
        local store, coins = bindPlayers(library)
        world.players("server-a").join(USER)
        world.advance(1)
        expect.equal(store.state(USER), "Held")
        expect.equal(store.read(USER, coins), { balance = 0 })
        world.advance(10)
        local name = store.nameOf(USER)
        local held = asTable(world.stored(name.store, name.key)) or {} :: { [unknown]: unknown }
        local owner = asTable((asTable(held.meta) or {} :: { [unknown]: unknown }).owner)
            or {} :: { [unknown]: unknown }
        expect.equal(owner.sessionId, "server-a#1", "the page shows the holder in meta.owner")

        world.players("server-a").leave(USER)
        world.advance(5)
        expect.equal(store.state(USER), "None")
        local left = asTable(world.stored(name.store, name.key)) or {} :: { [unknown]: unknown }
        local after = asTable((asTable(left.meta) or {} :: { [unknown]: unknown }).owner)
            or {} :: { [unknown]: unknown }
        expect.equal(after.sessionId, nil, "no holder once the player left")
        expect.equal(world.failures, {})
    end)
end
