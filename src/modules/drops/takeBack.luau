-- Gives an item on the ground of this server back to whoever dropped it: the `restore` operation
-- and the removal from `meta.ground` are one change of memory. Never yields. When the session
-- that dropped it has ended, there is nothing to do here: the record still lists the item, and
-- its next load gives it back.
local DropTypes = require("./DropTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local setGrounded = require("./setGrounded")

local function takeBack(state: DropTypes.State, item: string): PlayerDataTypes.Result<nil>
    local dropped = state.ground[item]
    if dropped == nil then
        return { ok = false, reason = "NotOnGround" }
    end
    local host = state.host
    if not host.isHeld(dropped.session) then
        state.ground[item] = nil
        dropped.cancel()
        return { ok = false, reason = "NotOnGround" }
    end
    local restored = host.apply(dropped.session, dropped.kind.restore, dropped.args, nil, "restore")
    if not restored.ok then
        return { ok = false, reason = restored.reason or "Refused", detail = restored.detail }
    end
    setGrounded(host, dropped.session, item, nil)
    state.ground[item] = nil
    dropped.cancel()
    return { ok = true, value = nil }
end

return takeBack
