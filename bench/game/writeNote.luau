-- The player writes a note: free text, of the size and the bytes the scenario gives. A library
-- with a size limit refuses it at the edit; without one the text goes into the profile as it is.
local GameContextTypes = require("./GameContextTypes")

local writeNote: GameContextTypes.Action = function(context, slot, session, args)
    local text = if args and args.text then args.text else "hello"
    local id = context.world.nextId("note")
    local written = session.apply("writeNote", { id = id, text = text })
    context.record(slot.userId, {
        kind = if written then "note" else "refused",
        id = id,
        amount = #text,
        detail = "notes",
    })
end

return writeNote
