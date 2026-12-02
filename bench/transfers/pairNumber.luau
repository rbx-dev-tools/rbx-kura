-- The number of the `n`th transfer a record sent to one target (design 11.3): its pair counts up
-- from the creation time of the source's key, in milliseconds (`firstSeq` of the inbox), read here
-- from the service itself. For the specs that name an entry by its key, "player/u1001#<number>".
local TransferFormat = require("./TransferFormat")
local WorldTypes = require("../sim/WorldTypes")

local function pairNumber(world: WorldTypes.World, source: string, n: number): number
    local key = string.match(source, "^player/(.+)$") or source
    local _, info = world.backend.read(TransferFormat.PLAYER_STORE, key)
    assert(info ~= nil, `no key for {source}`)
    return info.CreatedTime + n
end

return pairNumber
