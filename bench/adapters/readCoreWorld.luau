-- What a stored world record of the core means to the invariant checker: a chest of the test game.
-- A deposit is sent through the transfers module, so it waits in the inbox of the chest record
-- until a server that holds the chest credits it into the game's slice: the deposits and items
-- of that slice are the chest, and the entries still waiting are in transit.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local readCoreTransit = require("./readCoreTransit")
local readGameData = require("../game/readGameData")
local readRecord = require("../../src/core/record/readRecord")

local function readCoreWorld(value: unknown): AdapterTypes.StoredWorld
    local record = readRecord(value)
    if record == nil then
        return {}
    end
    local data = readGameData(record.data[CoreAdapterFormat.SLICE_KEY])
    return {
        chest = if data then { deposits = data.deposits, items = data.items } else nil,
        inTransit = readCoreTransit(record.zones),
    }
end

return readCoreWorld
