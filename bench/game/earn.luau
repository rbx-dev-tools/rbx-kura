-- The player earns coins, and sometimes finds a unique item. Value comes in: nothing to guard.
-- A build with the value-creating bug gives coins on top that nothing accounts for.
local GameContextTypes = require("./GameContextTypes")
local GameFormat = require("./GameFormat")
local mintItem = require("./mintItem")

local earn: GameContextTypes.Action = function(context, slot, session)
    if not session.apply("earn", {}) then
        return
    end
    context.record(slot.userId, { kind = "earn", amount = session.read().earned })
    local leak = context.build.leak
    if leak > 0 and session.apply("leak", { amount = leak }) then
        context.record(slot.userId, { kind = "bug", amount = leak })
    end
    if context.random.chance(GameFormat.MINT_CHANCE) then
        mintItem(context, slot, session)
    end
end

return earn
