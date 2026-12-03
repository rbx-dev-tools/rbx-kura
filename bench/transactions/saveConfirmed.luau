-- Saves a held record until a save is confirmed, as a game does before the next step of a pattern
-- that spans two records: a few tries, a second apart, while the session is held. Yields. True
-- once a save is "Saved".
local KuraTypes = require("../../src/KuraTypes")
local TradeFormat = require("./TradeFormat")
local TransferTypes = require("../transfers/TransferTypes")

local function saveConfirmed(core: TransferTypes.Core, session: KuraTypes.Session): boolean
    for _ = 1, TradeFormat.NAIVE_SAVE_TRIES do
        if not core.host.isHeld(session) then
            return false
        elseif core.save(session) == "Saved" then
            return true
        end
        core.services.tasks.wait(1)
    end
    return false
end

return saveConfirmed
