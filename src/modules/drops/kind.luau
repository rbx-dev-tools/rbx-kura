-- Declares a kind of item that can be dropped: the operation that marks it as on the ground,
-- the one that gives it back, and the transfer of a pick-up. The name is stored with every item
-- on the ground, so it must keep that name for as long as one may lie there.
local DropTypes = require("./DropTypes")

local function kind<A, D, R>(state: DropTypes.State, definition: DropTypes.KindDefinition<A, D, R>): DropTypes.Kind<A>
    local name = definition.name
    if type(name) ~= "string" or name == "" then
        error("a kind of dropped item needs a name: a string that is not empty", 0)
    elseif state.kinds[name] ~= nil then
        error(`the kind of dropped item "{name}" is declared twice`, 0)
    end
    local stored: DropTypes.Stored = {
        name = name,
        drop = definition.drop.name,
        restore = definition.restore.name,
        transfer = definition.transfer,
    }
    state.kinds[name] = stored
    return {
        name = name,
        stored = stored,
        accepts = function(_: A) end,
    }
end

return kind
