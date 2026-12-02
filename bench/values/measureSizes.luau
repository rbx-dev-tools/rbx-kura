-- The size of each profile as JSON and packed by the compact serializer, both as a data store counts
-- them (measureBytes through the fakes' JSONEncode, which compresses a buffer as Roblox does), the
-- packed buffer alone, and that buffer in plain base64 (the bench's stable text, uncompressed, as
-- before compression was known). Each packed form is unpacked and compared with the profile
-- first: a size is only reported for a round trip that holds.
local ValuesTypes = require("./ValuesTypes")
local encodeRobloxJson = require("../fakes/encodeRobloxJson")
local measureBytes = require("../../src/libraries/measureBytes")
local packValue = require("../../src/modules/serializers/compact/packValue")
local stableEncode = require("../fakes/stableEncode")
local unpackValue = require("../../src/modules/serializers/compact/unpackValue")

local function measureSizes(profiles: { ValuesTypes.Profile }): { ValuesTypes.SizeRow }
    local rows: { ValuesTypes.SizeRow } = {}
    for _, profile in profiles do
        local packed = packValue(profile.value)
        if stableEncode(unpackValue(packed)) ~= stableEncode(profile.value) then
            error(`the compact form of {profile.name} does not round-trip`)
        end
        table.insert(rows, {
            name = profile.name,
            source = profile.source,
            json = measureBytes(profile.value, encodeRobloxJson),
            packed = buffer.len(packed),
            base64 = #stableEncode(packed),
            stored = measureBytes(packed, encodeRobloxJson),
        })
    end
    return rows
end

return measureSizes
