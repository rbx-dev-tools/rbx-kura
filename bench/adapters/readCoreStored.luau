-- What a stored value of the core means to the invariant checker: the game's slice as its data,
-- under either key a build keeps it (`coreSliceOf`), the job id of `owner.sessionId` as the holder,
-- the epoch, the last session (its revision as text), the transfers waiting in its zones (in
-- transit), the transaction it is prepared for, whether it is on hold, and what the checks of the
-- schema read. A slice
-- the test game does not declare is a slice of the record other than the game's, or a field of the
-- game's slice the game does not know.
--
-- The game's slice is decoded through the entry of `coreSerializers` its record names, and its pair of
-- versions (the serializer version and the migration version, S3, S4) is given as stored.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local OrdersFormat = require("../../src/modules/orders/OrdersFormat")
local TransactionFormat = require("../../src/modules/transactions/TransactionFormat")
local coreSerializers = require("./coreSerializers")
local coreSliceOf = require("./coreSliceOf")
local inspectGameData = require("../game/inspectGameData")
local parseSessionId = require("../../src/core/naming/parseSessionId")
local readCoreOrders = require("./readCoreOrders")
local readCoreTransit = require("./readCoreTransit")
local readGameData = require("../game/readGameData")
local readHold = require("../../src/modules/orders/readHold")
local readRecord = require("../../src/core/record/readRecord")
local readZone = require("../../src/modules/transactions/readZone")

local function readCoreStored(value: unknown): AdapterTypes.StoredProfile
    local record = readRecord(value)
    if record == nil then
        return {}
    end
    local owner, last = record.meta.owner, record.meta.lastSession
    local holder: string? = nil
    if owner.sessionId ~= nil then
        holder = parseSessionId(owner.sessionId)
    end
    local encoded, twice = coreSliceOf(record.data)
    local serializers, versions = record.meta.serializers or {}, record.meta.versions or {}
    local serializer = serializers[CoreAdapterFormat.SLICE_KEY] or 0
    local entry = coreSerializers[serializer]
    local stored = if entry ~= nil and encoded ~= nil then entry.deserialize(encoded) else encoded
    local inspection = inspectGameData(stored)
    local unknown = table.clone(inspection.unknown)
    for key in record.data do
        if key ~= CoreAdapterFormat.SLICE_KEY and key ~= CoreAdapterFormat.RENAMED_SLICE_KEY then
            table.insert(unknown, key)
        end
    end
    table.sort(unknown)
    -- A transaction the record is prepared for and that is not resolved yet (T6), or a pending
    -- state this build cannot read, which is just as unresolved.
    local tx = readZone(record.zones[TransactionFormat.ZONE])
    local pending = if tx.pending ~= nil then tx.pending.id elseif tx.foreign ~= nil then "foreign" else nil
    -- On hold with no lift waiting: the owner lets no value out (X4).
    local lifting = false
    for _, order in readCoreOrders(record.zones) do
        lifting = lifting or order.kind == "lift"
    end
    local held = readHold(record.zones[OrdersFormat.ZONE_HOLD]) ~= nil and not lifting
    return {
        data = if stored ~= nil then readGameData(stored) else nil,
        holder = holder,
        epoch = owner.epoch,
        lastSession = if last then { session = last.session, revision = tostring(last.revision) } else nil,
        inTransit = readCoreTransit(record.zones),
        pending = pending,
        held = held,
        migrations = inspection.migrations,
        unknown = unknown,
        -- The game's slice under both keys doubles the player's value: no build can read that.
        corrupt = inspection.corrupt or twice,
        pair = { serializer = serializer, version = versions[CoreAdapterFormat.SLICE_KEY] or 0 },
    }
end

return readCoreStored
