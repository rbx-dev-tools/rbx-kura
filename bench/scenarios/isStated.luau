-- Whether the mode of an adapter's library states the requirement a violation breaches (C3): a
-- mode is judged against what it promises, and a breach of anything else is counted apart.
local AdapterTypes = require("../adapters/AdapterTypes")

local function isStated(adapter: AdapterTypes.Adapter, id: string): boolean
    local states = adapter.states
    return states == nil or table.find(states, id) ~= nil
end

return isStated
