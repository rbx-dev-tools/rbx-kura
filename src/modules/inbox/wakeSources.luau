-- Wakes every delivery loop of this server before its delay: a save landed or a session ended, so
-- an entry may have become durable, a credit given in memory confirmed, or a target gone. A loop
-- that is in the middle of a round is told to look again before it sleeps.
local InboxTypes = require("./InboxTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")

local function wakeSources(state: InboxTypes.State)
    local gates: { LibraryTypes.Gate<boolean> } = {}
    for _, source in state.sources do
        source.stirred = true
        local wake = source.wake
        if wake ~= nil then
            source.wake = nil
            table.insert(gates, wake)
        end
    end
    for _, wake in gates do
        wake.open(true)
    end
end

return wakeSources
