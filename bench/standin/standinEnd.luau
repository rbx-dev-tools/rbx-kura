-- Ends a session of the stand-in, once: out of the tables first, then the listeners hear it. A
-- save does the two steps around the `afterSave` of the plug-ins.
local StandinTypes = require("./StandinTypes")
local standinAnnounce = require("./standinAnnounce")
local standinLeave = require("./standinLeave")

local function standinEnd(context: StandinTypes.Context, memory: StandinTypes.Memory)
    if standinLeave(context, memory) then
        standinAnnounce(context, memory)
    end
end

return standinEnd
