-- Where the quarantine copy of a record lives (I4, design 32.4): the store `quarantine` of the same
-- game, environment and data version, keyed by the record it copies, through `buildName` (N1)..
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local subjectOf = require("./subjectOf")

local function nameQuarantine(context: NamingTypes.Context, id: number | string, isStudio: boolean): NamingTypes.Name
    local subject = subjectOf(id)
    if subject == nil then
        error(`"{id}" is not the id of a record: a slot or a member record is named with idOf`, 0)
    end
    return buildName(context, NamingFormat.QUARANTINE_KIND, subject, isStudio)
end

return nameQuarantine
