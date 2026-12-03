-- Puts an item of a held record on the ground of this server (requirement T1). Never yields.
--
-- Nothing leaves the record: the `drop` operation marks the item in its slice, and in the same
-- change of memory `meta.ground` lists it with what gives it back. The item belongs to the
-- dropper's key at every instant, whatever happens to this server. It goes back to its owner
-- when nobody took it for `DropFormat.DROP_RETURN_SECONDS` (a library constant, no option), when
-- the owner takes it back, or at the owner's next load.
--
-- Refusals: "NotLoaded", "AlreadyDropped", "TooMany" (`maxItems` already on the ground: the zone
-- stays bounded), "Invalid" (arguments a data store would refuse, or that hold a buffer), or what
-- the `drop` operation answered.
local DropFormat = require("./DropFormat")
local DropTypes = require("./DropTypes")
local Kura = require("./roblox_packages/Kura")
local readGround = require("./readGround")
local setGrounded = require("./setGrounded")
local takeBack = require("./takeBack")
local deepCopy = Kura.internal.deepCopy
local isStorable = Kura.internal.isStorable

local function drop<A>(
    state: DropTypes.State,
    id: Kura.Id,
    declared: DropTypes.Kind<A>,
    item: string,
    args: A
): Kura.Result<nil>
    local host = state.host
    local kind = declared.stored
    if state.kinds[kind.name] ~= kind then
        error(`the kind of dropped item "{kind.name}" was not declared by these drops`, 0)
    end
    local session = host.sessionOf(host.recordOf(id))
    if session == nil then
        return { ok = false, reason = "NotLoaded" }
    end
    local grounded = readGround(host.zone(session, DropFormat.ZONE_GROUND))
    if state.ground[item] ~= nil or grounded[item] ~= nil then
        return { ok = false, reason = "AlreadyDropped" }
    end
    local count = 0
    for _ in grounded do
        count += 1
    end
    if count >= state.maxItems then
        return { ok = false, reason = "TooMany", detail = "ground" }
    end
    local carried: unknown = nil
    if args ~= nil then
        -- No buffer: the pick-up credits the picker with these arguments, and a live value refuses
        -- a buffer (checkSlice), a refusal that would come after the dropper's debit and park the
        -- entry. Binary data travels encoded as text, never as raw bytes in a string, which are
        -- refused when they are not UTF-8 (docs/values.md, section 1).
        local storable, problem = isStorable(args, { refuseBuffers = true })
        if not storable then
            return { ok = false, reason = "Invalid", detail = problem }
        end
        carried = deepCopy(args)
    end

    local marked = host.apply(session, kind.drop, carried, nil, "debit")
    if not marked.ok then
        return { ok = false, reason = marked.reason or "Refused", detail = marked.detail }
    end
    setGrounded(host, session, item, { kind = kind.name, args = carried })
    local cancel = host.services.tasks.delay(DropFormat.DROP_RETURN_SECONDS, function()
        takeBack(state, item)
    end)
    state.ground[item] = { item = item, id = id, session = session, kind = kind, args = carried, cancel = cancel }

    if next(marked.deltas) ~= nil or next(marked.uniquesIn) ~= nil or next(marked.uniquesOut) ~= nil then
        -- The item must stay in the record: an operation that moves value is not a mark.
        local message = `drops: the operation "{kind.drop}" moved value, a drop must only mark the item`
        host.services.report.count("drops.moved", 1)
        if host.strict then
            host.services.report.fail(message)
        else
            host.services.report.warn(message)
        end
    end
    return { ok = true, value = nil }
end

return drop
