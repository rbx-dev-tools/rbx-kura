-- The tools of the naive adapter: each writes what it was asked straight into the store, with no
-- regard for the server that holds the record, and the servers never read the list. They exist to prove that the invariants of the tools bite.
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")
local createTemplate = require("../game/createTemplate")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")

local function createNaiveTools(profileStore: string): AdapterTypes.Tools
    return {
        erase = function(server: WorldTypes.Server, userId: number): boolean
            return (
                pcall(function()
                    server.getDataStore(profileStore):RemoveAsync(tostring(userId))
                end)
            )
        end,
        refund = function(server: WorldTypes.Server, userId: number, purchaseId: string): boolean
            return (
                pcall(function()
                    server.getDataStore(profileStore):UpdateAsync(tostring(userId), function(value: unknown): unknown
                        local data = readGameData(value) or createTemplate()
                        gameOperations.refundPurchase(data, { id = purchaseId })
                        return data
                    end)
                end)
            )
        end,
        sweep = function(_: WorldTypes.Server, _: { string }, _: GameTypes.Build): boolean
            return true
        end,
    }
end

return createNaiveTools
