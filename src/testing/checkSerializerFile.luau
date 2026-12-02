-- The check of one kept `serializer<n>.json` against entry n of its slice (S8, design 30.8): the entry
-- decodes each stored form without raising, and encodes the result back into the same stored form.
-- Each failure goes to `problems`, naming the slice, the entry, the file and the sample.
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local callGame = require("../libraries/callGame")
local decodeSnapshot = require("./decodeSnapshot")
local describeDifference = require("./describeDifference")
local throughJson = require("./throughJson")

local function checkSerializerFile(
    key: string,
    number: number,
    serializer: SliceTypes.Serializer,
    file: TestingTypes.SnapshotFile,
    json: TestingTypes.Json,
    problems: { string }
)
    local fileName = `serializer{number}.json`
    for position, kept in file.stored do
        local where = `{key} entry {number}, {fileName} sample {position}`
        local decodeFailure, decoded = callGame(true, serializer.deserialize, decodeSnapshot(kept))
        if decodeFailure ~= nil then
            table.insert(problems, `{where}: the entry does not decode it: {decodeFailure.message}`)
            continue
        end
        local encodeFailure, again = callGame(true, serializer.serialize, decoded)
        if encodeFailure ~= nil then
            table.insert(problems, `{where}: the entry does not encode again what it decoded: {encodeFailure.message}`)
            continue
        end
        local back, refused = throughJson(json, again)
        local difference = if refused == nil then describeDifference(kept, back) else refused
        if difference ~= nil then
            table.insert(
                problems,
                `{key} entry {number} does not give back {fileName}, sample {position}, {difference}: an entry was edited, or two entries were swapped`
            )
        end
    end
end

return checkSerializerFile
