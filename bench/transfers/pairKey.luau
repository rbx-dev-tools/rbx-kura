-- The key of the `n`th entry `source` sent on one pair, in a spec: `<named>#<number>`, where
-- `named` is the target in the source's outbox and the source in the target's inbox, and the number
-- counts from the creation of the source's key (`pairNumber`).
local WorldTypes = require("../sim/WorldTypes")
local pairNumber = require("./pairNumber")

local function pairKey(world: WorldTypes.World, source: string, named: string, n: number): string
    return `{named}#{string.format("%d", pairNumber(world, source, n))}`
end

return pairKey
