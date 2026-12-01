-- Sets or removes one entry of the index of a held profile (N8): the zone is replaced, never
-- changed in place, so the snapshot a save took keeps what it saw. An empty index leaves the
-- record. The next save of the profile writes it.
local RecordsFormat = require("./RecordsFormat")
local RecordsTypes = require("./RecordsTypes")
local SessionTypes = require("../session/SessionTypes")
local readIndex = require("./readIndex")

local function writeIndexEntry(profile: SessionTypes.Session, key: string, entry: RecordsTypes.IndexEntry?)
    local index = readIndex(profile.zones[RecordsFormat.INDEX_ZONE])
    if entry ~= nil then
        index[key] = entry
    else
        index[key] = nil
    end
    profile.zones[RecordsFormat.INDEX_ZONE] = if next(index) ~= nil then index else nil
end

return writeIndexEntry
