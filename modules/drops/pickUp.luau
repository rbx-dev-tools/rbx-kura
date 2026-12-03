-- A player picks up an item lying on the ground of this server (requirement T1): a transfer from
-- the dropper's record to the picker's. Never yields; the `Pending` settles as done once the
-- item is durably in the picker's record.
--
-- The debit of the transfer takes the item out of the dropper's slice, and in the same change of
-- memory the item leaves `meta.ground`: one snapshot, one write, with the outbox entry that
-- carries it. From there it is a transfer like any other: nothing reaches the picker before the
-- dropper's save, and a crash at any point leaves the item in exactly one key.
--
-- The dropper picking up their own item takes it back, with no transfer.
local DropTypes = require("./DropTypes")
local Kura = require("./roblox_packages/Kura")
local setGrounded = require("./setGrounded")
local takeBack = require("./takeBack")
local createPending = Kura.internal.createPending
local refusedPending = Kura.internal.refusedPending

local function pickUp(state: DropTypes.State, pickerId: Kura.Id, item: string): Kura.Pending<nil>
    local host = state.host
    local raise = host.services.report.fail
    local resume = host.services.tasks.resume
    local label = `pickUp>{item}`
    local badPicker = host.checkTarget(pickerId)
    if badPicker ~= nil then
        return refusedPending(label, resume, raise, "Invalid", badPicker)
    end
    local dropped = state.ground[item]
    if dropped == nil then
        return refusedPending(label, resume, raise, "NotOnGround")
    elseif host.sessionOf(dropped.session.record) ~= dropped.session then
        -- The record is no longer held as it was: its next load gives the item back.
        state.ground[item] = nil
        dropped.cancel()
        return refusedPending(label, resume, raise, "NotOnGround")
    end
    if host.recordOf(pickerId) == dropped.session.record then
        local back = takeBack(state, item)
        if not back.ok then
            return refusedPending(label, resume, raise, back.reason, back.detail)
        end
        local control = createPending(label, resume, raise)
        control.settle("done", { ok = true, value = nil })
        return control.pending
    end

    local pending = state.inbox.send(dropped.id, pickerId, dropped.kind.transfer, dropped.args)
    if pending.status() ~= "pending" then
        -- Refused before the debit: the item is still on the ground.
        return pending
    end
    setGrounded(host, dropped.session, item, nil)
    state.ground[item] = nil
    dropped.cancel()
    return pending
end

return pickUp
