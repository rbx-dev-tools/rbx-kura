-- A small module for the specs of the plug-in interface (design 11.1), with one zone of each
-- kind: `notes` is an owner zone, written as memory has it, and `mail` is a third-party zone,
-- kept as the key holds it less the entries memory lists as read in the zone `read`. It records
-- what the core called it with.
local KuraTypes = require("../KuraTypes")
local TestingTypes = require("./TestingTypes")
local asTable = require("../libraries/asTable")
local hostOf = require("../core/store/hostOf")

type Session = KuraTypes.Session
type SaveContext = KuraTypes.SaveContext

type Saved = TestingTypes.NotesSaved

type NotesPlugin = TestingTypes.NotesPlugin

local function createNotesPlugin(
    store: KuraTypes.Store,
    resolve: ((session: Session, seen: { [string]: unknown }) -> boolean)?
): NotesPlugin
    local saves: { Saved } = {}
    local ended: { string } = {}
    hostOf(store).register({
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
            outcome: KuraTypes.SaveOutcome,
            seen: { [string]: unknown },
            save: SaveContext
        )
            table.insert(saves, { outcome = outcome, mail = seen.mail, notes = save.memory.notes })
        end,
        resolveOnLoad = function(session: Session, seen: { [string]: unknown }): boolean
            return resolve == nil or resolve(session, seen)
        end,
    })
    hostOf(store).ended(function(session: Session)
        table.insert(ended, session.sessionId)
    end)
    return { saves = saves, ended = ended }
end

return createNotesPlugin
