-- Why value may not leave a record of the stand-in now, or nil when it may, as the core's
-- `exitRefusal` answers (design 7.3, 11.1): the local lease first ("Frozen"), then the first
-- reason a plug-in gives, for the record as a whole (`slice` nil) or for one slice.
local StandinTypes = require("./StandinTypes")
local standinExitsOpen = require("./standinExitsOpen")

local function standinExitRefusal(context: StandinTypes.Context, memory: StandinTypes.Memory, slice: string?): string?
    if not standinExitsOpen(context, memory) then
        return "Frozen"
    end
    for _, plugin in context.plugins do
        local blocked = plugin.exitBlocked
        local reason = if blocked ~= nil then blocked(memory.session, slice) else nil
        if reason ~= nil then
            return reason
        end
    end
    return nil
end

return standinExitRefusal
