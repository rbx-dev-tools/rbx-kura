-- Whether a data store is one of the stores of records the scenarios read (`RECORD_STORES`): the
-- players', the worlds' of every instance. Writes elsewhere (decisions, quarantine) are not.
local TransferFormat = require("./TransferFormat")

local function isRecordStore(store: string): boolean
    for _, place in TransferFormat.RECORD_STORES do
        if place.store == store then
            return true
        end
    end
    return false
end

return isRecordStore
