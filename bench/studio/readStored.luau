-- What the record of a player holds in its storage now, read fresh (not from the server's read
-- cache): the coins balance, and the session that holds it, nil once released. `found` is false
-- when the key holds no record of this library.
local StudioTypes = require("./StudioTypes")
local asTable = require("../../src/libraries/asTable")
local readRecord = require("../../src/core/record/readRecord")

local function readStored(game: StudioTypes.TestGame, id: number): StudioTypes.Stored
    local name = game.playerData.nameOf(id)
    local value = game.services.dataStores.getFresh(name.store, name.key)
    local record = readRecord(value)
    if record == nil then
        return { found = false, balance = nil, holder = nil }
    end
    local coins = asTable(record.data.coins)
    local balance = if coins ~= nil and type(coins.balance) == "number" then coins.balance else nil
    return { found = true, balance = balance, holder = record.meta.owner.sessionId }
end

return readStored
