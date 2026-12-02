-- The record a load under `freshOnJoin` takes (design 35.4): the stored one with no slice, no
-- migration version and no serializer version, so every declared slice starts from its default, and
-- the zone `meta.fresh` naming the visit; or nil when the record is kept as it is. Pure: write 1
-- runs it at each run.
--
--   by "handoff" (a profile)          cleared unless the release that freed it was a teleport's
--   by "visit" (a slot, a member)     cleared unless it started fresh in the visit given
--
-- The zones of the modules stay: a purchase granted, a transfer under way and a transaction are
-- facts of the record, not data of a slice, and clearing them would break exactly once.
local RecordFormat = require("../record/RecordFormat")
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local readVisit = require("../record/readVisit")

local function freshStart(rule: SessionTypes.FreshRule?, record: RecordTypes.Record): RecordTypes.Record?
    if rule == nil then
        return nil
    elseif rule.by == "handoff" and record.meta.owner.handoff == true then
        return nil
    elseif rule.by == "visit" and readVisit(record.zones) == rule.visit then
        return nil
    end
    local zones = table.clone(record.zones)
    local fresh: RecordTypes.Fresh = { visit = rule.visit }
    zones[RecordFormat.FRESH_ZONE] = fresh
    local meta = table.clone(record.meta)
    meta.versions = nil
    meta.serializers = nil
    return { format = record.format, data = {}, meta = meta, zones = zones }
end

return freshStart
