-- The record of format 2 a sample of a `v<m>.json` file stands for (design 30.8): the sample at
-- position `position` under its slice, at the file's version and serializer, and each slice of `others`
-- at its version, with the first sample of that slice's own `v<version>.json` (`kept`) as its data
-- and that file's serializer. A slice of `others` with no such file keeps its numbers and no data, as a
-- record of the unlocked mode can (C3). With no file, the record of a new player: no data at all.
local RecordFormat = require("../core/record/RecordFormat")
local RecordTypes = require("../core/record/RecordTypes")
local TestingTypes = require("./TestingTypes")
local decodeSnapshot = require("./decodeSnapshot")

local function assembleRecord(
    file: TestingTypes.SnapshotFile?,
    position: number,
    kept: (key: string, version: number) -> TestingTypes.SnapshotFile?
): RecordTypes.Record
    local data: { [string]: unknown } = {}
    local versions: { [string]: number } = {}
    local serializers: { [string]: number } = {}
    if file ~= nil then
        data[file.slice] = decodeSnapshot(file.stored[position])
        versions[file.slice] = file.version or 0
        serializers[file.slice] = file.serializer
        for other, numbers in file.others do
            versions[other] = numbers.version
            serializers[other] = numbers.serializer
            local otherFile = kept(other, numbers.version)
            if otherFile ~= nil and otherFile.stored[1] ~= nil then
                data[other] = decodeSnapshot(otherFile.stored[1])
                serializers[other] = otherFile.serializer
            end
        end
    end
    return {
        format = RecordFormat.FORMAT,
        data = data,
        meta = { owner = { epoch = 1, renewCount = 0 }, versions = versions, serializers = serializers },
        zones = {},
    }
end

return assembleRecord
