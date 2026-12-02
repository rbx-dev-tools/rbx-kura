-- For the specs of the concept pages and the cheat sheet: a store named "mygame" on a server of a
-- memory world, and what the key of a record holds, as the pages show it ("data" and "meta").
local DocsTypes = require("./DocsTypes")
local Kura = require("../../../src")
local Testing = require("../../../src/testing")
local asTable = require("../../../src/libraries/asTable")

local function openStore(world: Testing.MemoryWorld?, server: string?): DocsTypes.Opened
    local into = world or Testing.createMemoryWorld()
    local store = Kura.createStore({ services = into.server(server or "server-a"), storeName = "mygame" })
    return {
        world = into,
        store = store,
        stored = function(id: Kura.Id): { [unknown]: unknown }
            local name = store.nameOf(id)
            return asTable(into.stored(name.store, name.key)) or {}
        end,
    }
end

return openStore
