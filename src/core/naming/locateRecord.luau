-- Where the record named "<kind>/<key>" is stored, in the stores of this server's context: the
-- inverse of `recordName`. Nil for a name this game cannot place: a kind the naming does not
-- know, or a key `buildName` could not have made. A tester's record (N4) is found in the store of
-- its override; a slot or a member record (N7) in its player's own store.
local NamingFormat = require("./NamingFormat")
local NamingTypes = require("./NamingTypes")
local buildName = require("./buildName")
local nameRecord = require("./nameRecord")
local ownerOf = require("./ownerOf")
local parseName = require("./parseName")
local subjectOf = require("./subjectOf")

local function locateRecord(context: NamingTypes.Context, record: string, isStudio: boolean): NamingTypes.Name?
    local cut = string.find(record, NamingFormat.RECORD_SEPARATOR, 1, true)
    if cut == nil then
        return nil
    end
    local kind, key = string.sub(record, 1, cut - 1), string.sub(record, cut + 1)
    if kind == NamingFormat.SLOT_KIND or kind == NamingFormat.MEMBER_KIND then
        local userId = ownerOf(subjectOf(record))
        if userId == nil then
            return nil
        elseif userId < 0 and context.environment ~= "studio" then
            -- A Studio test player has no record anywhere else.
            return nil
        end
        return nameRecord(context, record, isStudio)
    elseif kind ~= NamingFormat.PLAYER_KIND and kind ~= NamingFormat.WORLD_KIND then
        return nil
    end
    local name: NamingTypes.Name = { store = buildName(context, kind, nil, isStudio).store, key = key }
    local _, _, subject = parseName(name)
    if subject == nil or subject.kind ~= kind then
        return nil
    end
    -- A player the configuration isolates (N4) may have a store of their own: the one their
    -- record is named with, when this is that record.
    if subject.kind == "player" then
        local own = nameRecord(context, subject.userId, isStudio)
        if own.key == key then
            return own
        end
    end
    return name
end

return locateRecord
