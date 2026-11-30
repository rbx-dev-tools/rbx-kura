-- The player writes free text: content of any size and of any bytes (requirement E7).
local GameTypes = require("../GameTypes")

local writeNote: GameTypes.Operation = function(data, args)
    local id, text = args.id, args.text
    if id == nil or text == nil then
        return false
    end
    data.notes[id] = text
    data.rev += 1
    return true
end

return writeNote
