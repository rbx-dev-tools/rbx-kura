-- A plain change of one slice, in memory, written by the next save (requirement A1). Never
-- yields. `edit` returns the new value, or nil to change nothing; in the writing mode `copy` it
-- gets a private copy it may change in place, in `clone` the frozen value (A10, design 19.2). An
-- edit that returns the value it was given changes nothing: no `changed`, nothing logged (A5).
--
-- Value leaves through operations, not through updates (A3): an update that lowers a declared
-- total or drops a unique item raises with `strictUpdates` (Studio and tests), and elsewhere is
-- applied and counted, because refusing it in production would turn a missed test into a broken
-- game.
--
-- A slice a plug-in reserves is not changed at all (`changeRefusal`): the update is refused with
-- the reason of the plug-in, "Busy" for a pending transaction, and `edit` is not called.
local OperationTypes = require("../operations/OperationTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local askAllow = require("./askAllow")
local callGame = require("../../libraries/callGame")
local changeRefusal = require("../session/changeRefusal")
local commitSlice = require("./commitSlice")
local failureVerb = require("../../libraries/failureVerb")
local kindRefusal = require("../records/kindRefusal")
local logReplay = require("./logReplay")
local originOf = require("./originOf")
local recordRefusal = require("../session/recordRefusal")
local reportImpure = require("./reportImpure")
local runEdit = require("./runEdit")
local warnSlowCopy = require("./warnSlowCopy")

local function refuse(reason: PlayerDataTypes.Reason, detail: unknown?): StoreTypes.Outcome
    return { ok = false, reason = reason, detail = detail, value = nil }
end

local function update(
    context: SessionTypes.Context,
    id: SessionTypes.Id,
    key: string,
    edit: StoreTypes.Edit
): StoreTypes.Outcome
    local session = context.held[id]
    if session == nil then
        return refuse("NotLoaded")
    elseif session.state ~= "Held" then
        return refuse("Releasing")
    end
    local wrongKind: PlayerDataTypes.Reason? = kindRefusal(context, session, key)
    if wrongKind ~= nil then
        return refuse(wrongKind)
    end
    local reserved: PlayerDataTypes.Reason? = changeRefusal(context, session, key, nil)
    if reserved ~= nil then
        return refuse(reserved)
    end
    if #context.allowHooks > 0 then
        local refused: PlayerDataTypes.Reason? = askAllow(context, {
            id = id,
            record = session.handle.record,
            slice = key,
            operation = nil,
            args = nil,
            counterpart = nil,
            origin = originOf(context, "game"),
        })
        if refused ~= nil then
            return refuse(refused)
        end
    end
    local entry = context.slices.slices[key]
    local old = session.data[key]
    local settings: OperationTypes.WriteSettings =
        { writes = entry.writes, doubleRun = entry.doubleRun, clock = context.services.clocks.clock }
    local failure, edited = callGame(context.detectYields, runEdit, entry, old, edit, settings)
    if failure ~= nil then
        context.raise(`an update of slice "{key}" {failureVerb(failure.kind)}: {failure.traceback}`)
        return refuse(failure.kind, failure)
    end
    local written = edited.written
    local difference = written.difference
    if difference ~= nil then
        reportImpure(context, `an update of slice "{key}"`, difference)
    end
    warnSlowCopy(context, key, written.seconds)
    local new = written.new
    if new == nil then
        return refuse("Refused")
    elseif not edited.changed then
        return { ok = true, value = old }
    end
    local reason: PlayerDataTypes.Reason? = edited.refusal
    if reason ~= nil then
        return refuse(reason, edited.detail)
    end
    local tooLarge: PlayerDataTypes.Reason?, why = recordRefusal(context, session, key, new, nil)
    if tooLarge ~= nil then
        return refuse(tooLarge, why)
    end
    local lowered = edited.lowered
    if lowered ~= nil then
        if context.strictUpdates then
            error(`an update of slice "{key}" lowers {lowered}: value leaves through an operation`, 0)
        end
        context.services.report.count("update.loweredTotal", 1)
        if not context.loweredWarned[key] then
            context.loweredWarned[key] = true
            context.services.report.warn(
                `an update of slice "{key}" lowered {lowered}: applied in production, but value must leave through an operation (A3)`
            )
        end
    end
    commitSlice(context, session, key, new, old, nil)
    logReplay(context, session, { kind = "edit", slice = key, edit = edit, writes = entry.writes, after = new })
    return { ok = true, value = new }
end

return update
