-- The other player of a gift or of a trade: the one the scenario named, or one drawn among the
-- players of the server with a live session. Nil when there is none.
local GameContextTypes = require("./GameContextTypes")
local GameTypes = require("./GameTypes")
local sortedKeys = require("./sortedKeys")

local function pickPartner(
    context: GameContextTypes.Context,
    slot: GameContextTypes.Slot,
    args: GameTypes.ActionArgs?
): GameContextTypes.Slot?
    if args ~= nil and args.other ~= nil then
        local named = context.slots[args.other]
        if named ~= nil and named ~= slot and named.session ~= nil and named.session.isActive() then
            return named
        end
        return nil
    end
    local others: { GameContextTypes.Slot } = {}
    for _, userId in sortedKeys(context.slots) do
        local other = context.slots[userId]
        if other ~= slot and other.session ~= nil and other.session.isActive() then
            table.insert(others, other)
        end
    end
    if #others == 0 then
        return nil
    end
    return others[context.random.integer(1, #others)]
end

return pickPartner
