-- For the specs of the API reference page: the library as a game's script finds it, with
-- `createStore` building every instance over one server of a memory world, as the engine does on
-- Roblox. The page's code then reads as a game writes it, with no `services`.
local DocsTypes = require("./DocsTypes")
local Kura = require("../../../src")
local Testing = require("../../../src/testing")

local function worldLibrary(world: Testing.MemoryWorld, jobId: string?): DocsTypes.Library
    local library = table.clone(Kura)
    library.createStore = function(config: Kura.Config): Kura.Store
        local given = table.clone(config)
        given.services = world.server(jobId or "server-a")
        return Kura.createStore(given)
    end
    return library
end

return worldLibrary
