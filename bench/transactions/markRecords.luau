-- What each record a server holds by its world side would lose if no write of it landed from now:
-- its value (coins, bag) or its zone of transactions changed since its key, or only its
-- progress (the `next` counter of its realm slice). Read from the memory of the server and from the
-- keys themselves, at one moment, with no yield. By record name ("world/wr1", "player/u1001").
local KuraTypes = require("../../src/KuraTypes")
local TradeTypes = require("./TradeTypes")
local TransactionFormat = require("../../modules/transactions/TransactionFormat")
local TransferFormat = require("../transfers/TransferFormat")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local readTrades = require("./readTrades")
local recordName = require("../../src/core/naming/recordName")
local shaped = require("../transfers/shaped")
local stableEncode = require("../fakes/stableEncode")

local REALM: TransferGameTypes.Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }

local function nextOf(data: unknown): number
    return if data ~= nil then shaped(REALM, data).next else 0
end

local function markRecords(
    stage: TradeTypes.Stage,
    node: TradeTypes.Node,
    ids: { KuraTypes.Id }
): { [string]: TradeTypes.RecordMark }
    local stored: { [string]: TradeTypes.Stored } = {}
    for _, one in readTrades(stage.world, {}) do
        stored[one.name] = one
    end
    local core = node.base.core
    local marks: { [string]: TradeTypes.RecordMark } = {}
    for _, id in ids do
        local name = recordName({ storeName = TransferFormat.GAME }, id, false)
        local key = stored[name]
        local data: { [string]: unknown } = if key ~= nil then key.record.data else {}
        -- The zone of the transactions as memory holds it, against the key: a transaction resolved
        -- or asked to abort in memory, which only the next write of the record carries.
        local host = core.host
        local session = host.sessionOf(host.recordOf(id))
        local zone = if session ~= nil then host.zone(session, TransactionFormat.ZONE) else nil
        local storedZone = if key ~= nil then key.record.zones[TransactionFormat.ZONE] else nil
        local value = stableEncode(zone) ~= stableEncode(storedZone)
        for _, slice in { "coins", "bag" } do
            value = value or stableEncode(core.read(id, slice)) ~= stableEncode(data[slice])
        end
        local memory = nextOf(core.read(id, "realm"))
        marks[name] = {
            value = value,
            progress = memory ~= nextOf(data.realm),
            next = memory,
            storedNext = nextOf(data.realm),
        }
    end
    return marks
end

return markRecords
