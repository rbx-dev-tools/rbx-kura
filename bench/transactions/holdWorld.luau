-- The session of a world on a server, by the instance that holds the worlds there: the one it
-- holds already, or a new load. Yields. Nil when the load failed.
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local worldSide = require("./worldSide")

local function holdWorld(node: TradeTypes.Node, worldId: string): KuraTypes.Session?
    local core, worlds = worldSide(node, worldId)
    local held = worlds[worldId]
    if held ~= nil and core.host.isHeld(held) then
        return held
    end
    local session = core.load(worldId)
    if session ~= nil then
        worlds[worldId] = session
    end
    return session
end

return holdWorld
