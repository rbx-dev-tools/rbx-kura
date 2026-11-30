-- Write 2 of the stand-in: the table of design 6.2 without the release request, with the zones
-- of every plug-in merged as design 11.1 says. Pure. Returns the record to write or nil, what the
-- key holds this save (also true for a write that had landed already), and the zones it held.
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local RecordTypes = require("../../src/core/record/RecordTypes")
local StandinTypes = require("./StandinTypes")
local readRecord = require("../../src/core/record/readRecord")

export type Snapshot = {
    revision: number,
    releasing: boolean,
    data: { [string]: unknown },
    save: InboxTypes.SaveContext,
    written: RecordTypes.Written,
}

local NONE: { [string]: unknown } = {}

local function standinSaveTransform(
    context: StandinTypes.Context,
    memory: StandinTypes.Memory,
    snapshot: Snapshot,
    value: unknown
): (RecordTypes.Record?, boolean, { [string]: unknown })
    local record = if value ~= nil then readRecord(value) else nil
    if record == nil or record.meta.erased ~= nil then
        return nil, false, NONE
    end
    local mine = memory.session.sessionId
    local owner, last = record.meta.owner, record.meta.lastSession
    local stored: number? = if last ~= nil and last.session == mine then last.revision else nil
    if owner.sessionId == nil and stored ~= nil and memory.releaseRevisions[stored] then
        return nil, true, record.zones
    elseif owner.sessionId ~= mine or owner.epoch ~= memory.epoch then
        return nil, false, NONE
    elseif stored ~= nil and stored >= snapshot.revision then
        return nil, true, record.zones
    end

    local data = table.clone(record.data)
    for key, slice in snapshot.data do
        data[key] = slice
    end
    local zones = table.clone(record.zones)
    for _, plugin in context.plugins do
        for _, zone in plugin.zones do
            zones[zone] = plugin.merge(zone, record.zones[zone], snapshot.save.memory[zone], snapshot.save)
        end
    end
    local holder: string? = if snapshot.releasing then nil else mine
    local written: RecordTypes.Record = {
        format = record.format,
        data = data,
        meta = {
            owner = { sessionId = holder, epoch = owner.epoch, renewCount = owner.renewCount + 1 },
            lastSession = { session = mine, revision = snapshot.revision },
            migrations = record.meta.migrations,
            written = snapshot.written,
        },
        zones = zones,
    }
    return written, true, record.zones
end

return standinSaveTransform
