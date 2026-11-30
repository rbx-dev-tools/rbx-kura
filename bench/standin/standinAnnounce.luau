-- Tells the listeners that a session of the stand-in ended.
local StandinTypes = require("./StandinTypes")

local function standinAnnounce(context: StandinTypes.Context, memory: StandinTypes.Memory)
    for _, listener in table.clone(context.endListeners) do
        listener(memory.session)
    end
end

return standinAnnounce
