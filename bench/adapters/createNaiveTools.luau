-- The tools of the naive adapter: each writes what it was asked straight into the store, with no
-- regard for the server that holds the record, and the servers never read the switches or the
-- tester list. They exist to prove that the invariants of the tools bite.
local AdapterTypes = require("./AdapterTypes")
local GameTypes = require("../game/GameTypes")
local WorldTypes = require("../sim/WorldTypes")
local asTable = require("../../src/libraries/asTable")
local createTemplate = require("../game/createTemplate")
local gameOperations = require("../game/gameOperations")
local readGameData = require("../game/readGameData")

local CONFIG_STORE = "NaiveConfig"

local function createNaiveTools(profileStore: string): AdapterTypes.Tools
    local function setFlag(server: WorldTypes.Server, key: string, name: string, on: boolean): boolean
        return (
            pcall(function()
                server.getDataStore(CONFIG_STORE):UpdateAsync(key, function(value: unknown): unknown
                    local flags: { [string]: boolean } = {}
                    local stored: { [unknown]: unknown } = asTable(value) or {}
                    for flag, set in stored do
                        if type(flag) == "string" and set == true then
                            flags[flag] = true
                        end
                    end
                    flags[name] = on
                    return flags
                end)
            end)
        )
    end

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
        setSwitch = function(server: WorldTypes.Server, channel: string, on: boolean): boolean
            return setFlag(server, "switches", channel, on)
        end,
        isolate = function(server: WorldTypes.Server, userId: number, on: boolean): boolean
            return setFlag(server, "testers", tostring(userId), on)
        end,
        sweep = function(_: WorldTypes.Server, _: { string }, _: GameTypes.Build): boolean
            return true
        end,
    }
end

return createNaiveTools
