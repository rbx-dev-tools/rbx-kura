-- A small module for the specs of the plug-in interface (design 11.1), with one zone of each
-- kind: `notes` is an owner zone, written as memory has it, and `mail` is a third-party zone,
-- kept as the key holds it less the entries memory lists as read in the zone `read`. It records
-- what the core called it with.
local PlayerDataTypes = require("../PlayerDataTypes")
local asTable = require("../libraries/asTable")

type Session = PlayerDataTypes.Session
type SaveContext = PlayerDataTypes.SaveContext

export type Saved = { outcome: PlayerDataTypes.SaveOutcome, mail: unknown, notes: unknown }

export type NotesPlugin = {
    -- Every `afterSave`, in order: the outcome, the zone `mail` the transform saw, and the zone
    -- `notes` of the snapshot the save carried.
    saves: { Saved },
    -- The session ids `ended` was told of, in order.
    ended: { string },
}

local function createNotesPlugin(
    playerData: PlayerDataTypes.PlayerData,
    resolve: ((session: Session, seen: { [string]: unknown }) -> boolean)?
): NotesPlugin
    local saves: { Saved } = {}
    local ended: { string } = {}
    playerData.host.register({
        name = "notes",
        zones = { "notes", "mail", "read" },
        merge = function(zone: string, stored: unknown, memory: unknown, save: SaveContext): unknown
            if zone ~= "mail" then
                return memory
            end
            local read: { [unknown]: unknown } = asTable(save.memory.read) or {}
            local kept: { [unknown]: unknown } = {}
            local entries: { [unknown]: unknown } = asTable(stored) or {}
            for key, value in entries do
                if read[key] == nil then
                    kept[key] = value
                end
            end
            return if next(kept) ~= nil then kept else nil
        end,
        afterSave = function(
            _: Session,
            outcome: PlayerDataTypes.SaveOutcome,
            seen: { [string]: unknown },
            save: SaveContext
        )
            table.insert(saves, { outcome = outcome, mail = seen.mail, notes = save.memory.notes })
        end,
        resolveOnLoad = function(session: Session, seen: { [string]: unknown }): boolean
            return resolve == nil or resolve(session, seen)
        end,
    })
    playerData.host.ended(function(session: Session)
        table.insert(ended, session.sessionId)
    end)
    return { saves = saves, ended = ended }
end

return createNotesPlugin
