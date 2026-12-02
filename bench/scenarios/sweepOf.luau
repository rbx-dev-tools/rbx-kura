-- The sweep tool of an adapter (capability `sweep`) as a tool of one server: it is handed every key
-- of the adapter's decision store, which stands for the listing a real tool reads. Nil when the
-- adapter has no sweep. `build` is the build the tool declares: the one a tool rolled out.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")

local function sweepOf(
    world: WorldTypes.World,
    adapter: AdapterTypes.Adapter,
    build: GameTypes.Build
): ((server: WorldTypes.Server) -> boolean)?
    local sweep, decisions = adapter.tools.sweep, adapter.decisions
    if sweep == nil then
        return nil
    end
    return function(server: WorldTypes.Server): boolean
        return sweep(server, if decisions ~= nil then world.backend.keys(decisions) else {}, build)
    end
end

return sweepOf
