-- What the key of a player holds, read from the service itself, for specs: its coins, whether it
-- has the item, and its zone `tx`.
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local TransactionTypes = require("../../src/modules/transactions/TransactionTypes")
local TransferFormat = require("../transfers/TransferFormat")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local WorldTypes = require("../sim/WorldTypes")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../src/modules/transactions/readZone")
local shaped = require("../transfers/shaped")

local COINS: TransferGameTypes.Coins = { balance = 0, minted = 0, sent = {}, received = {} }
local BAG: TransferGameTypes.Bag = { items = {}, minted = {}, gave = {}, got = {} }

local function storedPlayer(
    world: WorldTypes.World,
    userId: number,
    item: string
): (number, boolean, TransactionTypes.Memory)
    local record = readRecord((world.backend.read(TransferFormat.PLAYER_STORE, `u{userId}`)))
    assert(record ~= nil, "no record")
    local coins, bag = shaped(COINS, record.data.coins or COINS), shaped(BAG, record.data.bag or BAG)
    return coins.balance, bag.items[item] ~= nil, readZone(record.zones[TransactionFormat.ZONE])
end

return storedPlayer
