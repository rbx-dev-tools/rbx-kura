-- The teleport data a player of the `teleport` scenario came with, checked field by field: it
-- comes from the client. Nil after a plain join, or when anything is missing or of another type.
local StudioTypes = require("./StudioTypes")
local asTable = require("../../src/libraries/asTable")

local function readTeleportNote(data: unknown): StudioTypes.TeleportNote?
    local note = asTable(data)
    if note == nil then
        return nil
    end
    local run, askedAt, sentAt = note.studioRun, note.askedAt, note.sentAt
    if type(run) ~= "string" or type(askedAt) ~= "number" or type(sentAt) ~= "number" then
        return nil
    end
    -- A test run is the run id, "-" and the scenario: letters, digits and one dash. The core checks
    -- the length when it builds the store names.
    if string.match(run, "^%w+%-teleport$") == nil then
        return nil
    end
    return { studioRun = run, askedAt = askedAt, sentAt = sentAt }
end

return readTeleportNote
