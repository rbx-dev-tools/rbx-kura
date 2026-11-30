-- Writes one of the world chests, keys no player owns, with UpdateAsync. The change is keyed by an id, so
-- trying again after an error cannot apply it twice. Returns whether a try was seen to succeed;
-- false leaves the outcome unknown, since a try that raised may still have been written.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local GameTypes = require("./GameTypes")
local asTable = require("../../src/libraries/asTable")
local readGameData = require("./readGameData")

local function updateChest(context: GameContextTypes.Context, change: (chest: GameTypes.ChestData) -> ()): boolean
    local key = GameFormat.CHEST_KEY_PREFIX .. context.random.integer(1, GameFormat.CHEST_COUNT)
    local store = context.server.getDataStore(GameFormat.WORLD_STORE)
    for attempt = 1, GameFormat.CHEST_ATTEMPTS do
        local ok = pcall(function()
            store:UpdateAsync(key, function(value)
                -- The chest has the shape of two fields of a profile, so the same reader narrows it.
                local fields = asTable(value)
                local read = readGameData({
                    deposits = if fields then fields.deposits else nil,
                    items = if fields then fields.items else nil,
                })
                local chest: GameTypes.ChestData = {
                    deposits = if read then read.deposits else {},
                    items = if read then read.items else {},
                }
                change(chest)
                return chest
            end)
        end)
        if ok then
            return true
        end
        if attempt < GameFormat.CHEST_ATTEMPTS then
            context.server.sleep(attempt)
        end
    end
    return false
end

return updateChest
