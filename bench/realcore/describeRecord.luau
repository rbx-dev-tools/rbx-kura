-- What a key holds, as the fields of an event: the owner, the epoch, the counters, the last
-- write of an owner, a release request, and the slice of the run. Sessions and servers are named
-- by digests (`maskSession`). `updatedMs` is the stamp of the data store service, the one clock
-- every task reads the same, and `userIds` the number of user ids the key is tagged with.
local CoreRunFormat = require("./CoreRunFormat")
local CoreRunTypes = require("./CoreRunTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")
local asTable = require("../../src/libraries/asTable")
local digestText = require("./digestText")
local maskSession = require("./maskSession")
local readRecord = require("../../src/core/record/readRecord")

local function describeRecord(value: unknown, info: ServiceTypes.KeyInfo?): CoreRunTypes.Fields
    local record = readRecord(value)
    if record == nil then
        return { present = value ~= nil, readable = false }
    end
    local meta = record.meta
    local owner, last, request, written = meta.owner, meta.lastSession, meta.release, meta.written
    local progress = asTable(record.data[CoreRunFormat.SLICE_KEY])
    local fields: CoreRunTypes.Fields = {
        present = true,
        readable = true,
        epoch = owner.epoch,
        renewCount = owner.renewCount,
    }
    if owner.sessionId ~= nil then
        fields.owner = maskSession(owner.sessionId)
    end
    if last ~= nil then
        fields.lastSession = maskSession(last.session)
        fields.lastRevision = last.revision
    end
    if request ~= nil then
        fields.requestBy = maskSession(request.by)
        fields.requestTarget = maskSession(request.target)
    end
    if written ~= nil then
        fields.writer = digestText(written.server)
    end
    if info ~= nil then
        fields.updatedMs = info.UpdatedTime
        fields.userIds = #info:GetUserIds()
    end
    if progress ~= nil then
        fields.coins = progress.coins
        fields.visits = progress.visits
    end
    return fields
end

return describeRecord
