-- One stored record by its name ("player/u1001"), read from the service itself, or nil.
local TransferTypes = require("./TransferTypes")
local WorldTypes = require("../sim/WorldTypes")
local readStored = require("./readStored")

local function findStored(world: WorldTypes.World, name: string): TransferTypes.Stored?
    for _, one in readStored(world, {}) do
        if one.name == name then
            return one
        end
    end
    return nil
end

return findStored
