-- Support tools page: read a record freely, change it only through a call of Kura.
local Kura = require("../../../../src")

--- page
-- Yields. Reading is always safe: no session, nothing written, whoever holds the record.
-- Changing goes through a call of Kura, which checks the session first.
local function changeSafely(store: Kura.Store, userId: number): string
    local viewed = store.viewAsync(userId)
    if not viewed.ok or not viewed.value.exists then
        return "Nothing to change."
    elseif viewed.value.held then
        return "Not reset: the player is playing." -- a live server holds the record
    end
    local reset = store.resetAsync(userId)
    return if reset.ok then "Reset." else `Not reset: {reset.reason}.`
end
--- end

return changeSafely
