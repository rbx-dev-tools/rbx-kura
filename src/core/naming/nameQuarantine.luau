-- Where the quarantine copy of a record lives (I4, design 32.4): the store `quarantine` of the same
-- game, environment and data version, keyed by the record it copies, through `buildName` (N1). A
-- player the configuration isolates (N4) gets the copies of the override, as for the record.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local applyOverride = require("./applyOverride")
local buildName = require("./buildName")
local ownerOf = require("./ownerOf")
local subjectOf = require("./subjectOf")

local function nameQuarantine(context: NamingTypes.Context, id: number | string, isStudio: boolean): NamingTypes.Name
    local subject = subjectOf(id)
    if subject == nil then
        error(`"{id}" is not the id of a record: a slot or a member record is named with idOf`, 0)
    end
    local userId = ownerOf(subject)
    local testers = context.testers
    local own = if testers ~= nil and userId ~= nil then applyOverride(context, testers[userId]) else context
    return buildName(own, NamingFormat.QUARANTINE_KIND, subject, isStudio)
end

return nameQuarantine
