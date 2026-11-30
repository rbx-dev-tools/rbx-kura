-- The size of each profile as JSON and packed by the compact codec, both as a data store counts
-- them (measureBytes), and the packed buffer alone. Each packed form is unpacked and compared with
-- the profile first: a size is only reported for a round trip that holds.
local ValuesTypes = require("./ValuesTypes")
local measureBytes = require("../../src/libraries/measureBytes")
local packValue = require("../../src/modules/codecs/compact/packValue")
local stableEncode = require("../fakes/stableEncode")
local unpackValue = require("../../src/modules/codecs/compact/unpackValue")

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
            json = measureBytes(profile.value),
            packed = buffer.len(packed),
            stored = measureBytes(packed),
        })
    end
    return rows
end

return measureSizes
