-- What happens to the user ids and the metadata of a key when an UpdateAsync transform returns the
-- value alone: kept, or cleared. Three requests.
local DataStoreTypes = require("../../../fakes/DataStoreTypes")
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")

local function count(fields: { [string]: unknown }): number
    local total = 0
    for _ in fields do
        total += 1
    end
    return total
end

local measurement: RealTypes.Measurement = {
    name = "updateDropsMetadata",
    question = "-",
    fake = "the user ids are cleared by a write that gives none; metadata is not modelled",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, "updateDropsMetadata"
        engine.setWithMetadata(
            context.storeName,
            key,
            { n = 1 },
            { RealFormat.PLACEHOLDER_USER_ID },
            { origin = "conformance" }
        )

        local seenUserIds, seenMetadata = -1, -1
        local _, written = store:UpdateAsync(key, function(_value: unknown, info: DataStoreTypes.KeyInfo?)
            if info ~= nil then
                seenUserIds = #info:GetUserIds()
                seenMetadata = count(info:GetMetadata())
            end
            return { n = 2 }
        end)
        local _, after = store:GetAsync(key)
        if written == nil or after == nil then
            return { skipped = true, reading = "the key gave no key info back", fields = {} }
        end

        local userIds, metadata = #after:GetUserIds(), count(after:GetMetadata())
        local function fate(left: number): string
            return if left > 0 then "kept" else "cleared"
        end
        local kept = `the user ids were {fate(userIds)} and the metadata was {fate(metadata)}`
        return {
            reading = `after a transform that returned the value alone, {kept}`,
            fields = {
                transformSawUserIds = seenUserIds,
                transformSawMetadataKeys = seenMetadata,
                returnedUserIds = #written:GetUserIds(),
                returnedMetadataKeys = count(written:GetMetadata()),
                storedUserIds = userIds,
                storedMetadataKeys = metadata,
            },
        }
    end,
}

return measurement
