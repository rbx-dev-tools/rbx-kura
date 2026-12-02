-- One view of a record this server does not hold (requirement A17, design 29.1): one read of the
-- key, the value the service holds now (`getFresh`), and nothing else. No `UpdateAsync`, no
-- `SetAsync`: a view can neither take a record, nor leave a release request, nor save a
-- migration. A corrupt record is refused as a load refuses it, and is not quarantined: the view
-- wrote nothing and sent nobody away.
--
-- Returns the answer, and whether it came from a read that answered: only such an answer is kept.
-- A refusal before the read and a read that failed are not. A throttle code on the read pauses
-- the views as it pauses the writes that can wait (E3).
local BudgetFormat = require("../budget/BudgetFormat")
local NamingTypes = require("../naming/NamingTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local ServiceTypes = require("../services/ServiceTypes")
local SessionFormat = require("../session/SessionFormat")
local SessionTypes = require("../session/SessionTypes")
local ViewTypes = require("./ViewTypes")
local buildView = require("./buildView")
local callWithin = require("../../libraries/callWithin")
local classifyThrottle = require("../budget/classifyThrottle")
local decodeView = require("./decodeView")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local readKeyFacts = require("../record/readKeyFacts")
local tellCall = require("../health/tellCall")
local viewRefusal = require("./viewRefusal")

type Result = PlayerDataTypes.Result<PlayerDataTypes.View>
type Read = { value: unknown, info: ServiceTypes.KeyInfo? }

local function failed(reason: PlayerDataTypes.Reason, detail: unknown): Result
    return { ok = false, reason = reason, detail = detail }
end

-- The answer a read that answered gives: the view, or the refusal a load would give.
local function answerOf(
    context: SessionTypes.Context,
    value: unknown,
    kind: NamingTypes.RecordKind?,
    info: ServiceTypes.KeyInfo?
): Result
    local registry = context.slices
    local decoded =
        decodeView(registry, context.mode, value, context.services.server.isStudio, kind, readKeyFacts(info))
    if decoded.kind == "absent" then
        return { ok = true, value = buildView(registry, false, false, {}, nil) }
    elseif decoded.kind == "found" then
        return { ok = true, value = buildView(registry, true, decoded.held, decoded.data, decoded.info) }
    elseif decoded.kind == "refused" then
        return failed(decoded.reason, decoded.detail)
    end
    return exhaustiveMatch(decoded.kind)
end

local function readView(
    context: SessionTypes.Context,
    views: ViewTypes.Views,
    name: NamingTypes.Name,
    kind: NamingTypes.RecordKind?
): (Result, boolean)
    local refused: PlayerDataTypes.Reason? = viewRefusal(context, views)
    if refused ~= nil then
        return failed(refused, nil), false
    end
    local services = context.services
    local clocks, tasks = services.clocks, services.tasks
    table.insert(views.reads, clocks.clock())
    services.report.count("view.read", 1)
    local answer = callWithin(
        tasks.spawn,
        tasks.delay,
        tasks.resume,
        SessionFormat.CALL_TIMEOUT_SECONDS,
        function(): Read
            local value, info = services.dataStores.getFresh(name.store, name.key)
            return { value = value, info = info }
        end
    )
    tellCall(context, answer)
    if answer.status == "returned" then
        return answerOf(context, answer.value.value, kind, answer.value.info), true
    elseif answer.status == "raised" then
        local level = classifyThrottle(answer.failure.message)
        if level ~= nil then
            local seconds = if level == "server"
                then BudgetFormat.SERVER_PAUSE_SECONDS
                else BudgetFormat.EXPERIENCE_PAUSE_SECONDS
            views.pausedUntil = math.max(views.pausedUntil, clocks.clock() + seconds)
        end
        return failed("ReadFailed", answer.failure.message), false
    elseif answer.status == "timeout" then
        return failed("ReadFailed", "the read gave no answer in time"), false
    end
    local unreachable = exhaustiveMatch(answer.status)
    return unreachable, false
end

return readView
