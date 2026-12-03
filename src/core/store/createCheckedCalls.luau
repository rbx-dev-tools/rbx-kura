-- The calls of the store that yield and can be refused (requirement A13): each answers the
-- reasons of that call, checked by `narrowResult` against its list in `ReasonFormat`, so a path
-- of the plumbing below that answers a reason the type of its call lacks raises in tests
-- (`unexpectedReason`). The plumbing answers any `Reason`; only these are given to the game.
local KuraTypes = require("../../KuraTypes")
local ReasonFormat = require("./ReasonFormat")
local SessionTypes = require("../session/SessionTypes")
local StoreTypes = require("./StoreTypes")
local answerLoadRefused = require("../session/answerLoadRefused")
local createAdminApi = require("./createAdminApi")
local createToolsApi = require("../tools/createToolsApi")
local createViews = require("../view/createViews")
local loadRefusal = require("../records/loadRefusal")
local loadSession = require("../session/loadSession")
local narrowResult = require("../../libraries/narrowResult")
local releaseOwned = require("../records/releaseOwned")
local teleportSession = require("../session/teleportSession")
local unexpectedReason = require("./unexpectedReason")
local waitForLoadAsync = require("../session/waitForLoad")

type Id = KuraTypes.Id
type Result<R> = KuraTypes.Result<R>

local function createCheckedCalls(
    context: SessionTypes.Context,
    saveAsync: (id: Id) -> KuraTypes.SaveOutcome,
    records: StoreTypes.RecordsCalls
): StoreTypes.CheckedCalls
    local unexpected = unexpectedReason(context)
    local admin = createAdminApi(context, saveAsync)
    local tools = createToolsApi(context)
    local views = createViews(context)

    local function loadAny(id: Id, cancelled: (() -> boolean)?, mode: KuraTypes.LoadMode?): Result<KuraTypes.Session>
        local refused: KuraTypes.Reason? = loadRefusal(context, id, mode or "ask")
        if refused ~= nil then
            answerLoadRefused(context, id, refused, false)
            return { ok = false, reason = refused }
        end
        local session, reason: KuraTypes.Reason?, detail: string? = loadSession(context, id, cancelled, mode or "ask")
        if session == nil then
            answerLoadRefused(context, id, reason or "Cancelled", cancelled ~= nil and cancelled(), detail)
            return { ok = false, reason = reason or "Cancelled", detail = detail }
        end
        return { ok = true, value = session.handle }
    end

    local function teleport(id: Id, send: () -> (), cancelled: (() -> boolean)?): Result<nil>
        if
            context.kinds ~= nil
            and type(id) == "number"
            and context.held[id] ~= nil
            and not releaseOwned(context, id, "Teleported")
        then
            -- A slot or a member record of the player did not save: nobody is sent (N7).
            return { ok = false, reason = "SaveFailed" }
        end
        return teleportSession(context, id, send, cancelled)
    end

    return {
        loadAsync = function(id: Id, cancelled: (() -> boolean)?, mode: KuraTypes.LoadMode?)
            return narrowResult<<KuraTypes.Session, KuraTypes.LoadReason>>(
                loadAny(id, cancelled, mode),
                ReasonFormat.LOAD,
                "loadAsync",
                unexpected
            )
        end,
        viewAsync = function(id: Id)
            return narrowResult<<KuraTypes.View, KuraTypes.ViewReason>>(
                views(id),
                ReasonFormat.VIEW,
                "viewAsync",
                unexpected
            )
        end,
        teleportAsync = function(id: Id, send: () -> (), cancelled: (() -> boolean)?)
            return narrowResult<<nil, KuraTypes.TeleportRefusal>>(
                teleport(id, send, cancelled),
                ReasonFormat.TELEPORT,
                "teleportAsync",
                unexpected
            )
        end,
        waitForLoadAsync = function(id: Id, maxSeconds: number?)
            local waited = waitForLoadAsync(context, id, maxSeconds)
            return narrowResult<<KuraTypes.Session, KuraTypes.WaitReason>>(
                waited,
                ReasonFormat.WAIT,
                "waitForLoadAsync",
                unexpected
            )
        end,
        createRecordAsync = function(id: Id)
            return narrowResult<<KuraTypes.Session, KuraTypes.CreateRecordReason>>(
                records.createRecordAsync(id),
                ReasonFormat.CREATE_RECORD,
                "createRecordAsync",
                unexpected
            )
        end,
        deleteRecordAsync = function(id: Id)
            return narrowResult<<nil, KuraTypes.DeleteRecordReason>>(
                records.deleteRecordAsync(id),
                ReasonFormat.DELETE_RECORD,
                "deleteRecordAsync",
                unexpected
            )
        end,
        resetAsync = function(id: Id)
            return narrowResult<<KuraTypes.SaveOutcome, KuraTypes.ResetReason>>(
                admin.resetAsync(id),
                ReasonFormat.RESET,
                "resetAsync",
                unexpected
            )
        end,
        eraseAsync = function(id: Id)
            return narrowResult<<nil, KuraTypes.EraseReason>>(
                admin.eraseAsync(id),
                ReasonFormat.ERASE,
                "eraseAsync",
                unexpected
            )
        end,
        readQuarantineAsync = function(id: Id)
            return narrowResult<<KuraTypes.QuarantineCopy?, KuraTypes.QuarantineReason>>(
                admin.readQuarantineAsync(id),
                ReasonFormat.QUARANTINE,
                "readQuarantineAsync",
                unexpected
            )
        end,
        repairCorruptAsync = function(id: Id, record: unknown)
            return narrowResult<<nil, KuraTypes.RepairReason>>(
                admin.repairCorruptAsync(id, record),
                ReasonFormat.REPAIR,
                "repairCorruptAsync",
                unexpected
            )
        end,
        exportAsync = function(userId: number)
            return narrowResult<<KuraTypes.PlayerExport, KuraTypes.ExportReason>>(
                tools.exportAsync(userId),
                ReasonFormat.EXPORT,
                "exportAsync",
                unexpected
            )
        end,
        listVersionsAsync = function(id: Id, fromMs: number?, toMs: number?)
            return narrowResult<<{ KuraTypes.RecordVersion }, KuraTypes.VersionsReason>>(
                tools.listVersionsAsync(id, fromMs, toMs),
                ReasonFormat.VERSIONS,
                "listVersionsAsync",
                unexpected
            )
        end,
        restoreAsync = function(id: Id, atMs: number, options: KuraTypes.RestoreOptions?)
            return narrowResult<<KuraTypes.SaveOutcome, KuraTypes.RestoreReason>>(
                tools.restoreAsync(id, atMs, options),
                ReasonFormat.RESTORE,
                "restoreAsync",
                unexpected
            )
        end,
    }
end

return createCheckedCalls
