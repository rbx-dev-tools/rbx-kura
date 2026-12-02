-- For the specs of the migrations page: one build of a game on a server of a memory world. It
-- declares its slices with `declare`, loads the player and hands back the store and what `declare`
-- returned. `leave` saves and releases the player, as when they leave the server, so that the next
-- build loads what this one saved.
local DocsTypes = require("./DocsTypes")
local Kura = require("../../../src")
local Testing = require("../../../src/testing")

local function playBuild<H>(
    world: Testing.MemoryWorld,
    server: string,
    userId: number,
    declare: (store: Kura.Store) -> H
): DocsTypes.Build<H>
    local store = Kura.createStore({ services = world.server(server), storeName = "docs" })
    local handles = declare(store)
    local loaded = store.loadAsync(userId)
    if not loaded.ok then
        error(`{server}: the load was refused: {loaded.reason}`, 2)
    end
    return {
        store = store,
        handles = handles,
        leave = function()
            local session = store.sessionOf(userId)
            local saved = if session ~= nil then store.releaseAsync(session) else nil
            if saved ~= "Saved" then
                error(`{server}: the release answered {tostring(saved)}`, 2)
            end
        end,
    }
end

return playBuild
