-- What a view makes of one stored value (requirement A17, design 29.1). Pure, like the load it
-- follows (design 10, 30.3), and on a copy: `readRecord`, the refusals of a load (an erased record,
-- one of the other mode), then `prepareLoad` as a load runs it: "NewerData" from the stored
-- numbers, `validateSerialized`, each slice decoded with its stored codec entry, the steps and
-- moves in the sealed order, the check after decoding; then `deepFreeze`. Nothing it produces is
-- ever written: the steps it ran are forgotten with the view (S2).
--
-- An absent key is `absent`, never the defaults passed off as data. `held` is whether a session
-- owns the record, read from the stored owner: the value is then what that session last saved.
--
-- `kind` is the kind of the record the id names (N7): only the slices that kind holds are decoded,
-- as its load does.
--
-- `facts` is what the key info of the read said (A31): the view's `info` carries it.
local ControlTypes = require("../control/ControlTypes")
local NamingTypes = require("../naming/NamingTypes")
local PlayerDataTypes = require("../../PlayerDataTypes")
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("../slices/SliceTypes")
local ViewTypes = require("./ViewTypes")
local deepFreeze = require("../../libraries/deepFreeze")
local isSessionRecord = require("../record/isSessionRecord")
local prepareLoad = require("../slices/prepareLoad")
local readRecord = require("../record/readRecord")
local storedInfo = require("./storedInfo")

local function refuse(reason: PlayerDataTypes.Reason, detail: string?): ViewTypes.Decoded
    return { kind = "refused", reason = reason, detail = detail }
end

local function decodeView(
    registry: SliceTypes.Registry,
    mode: ControlTypes.Mode,
    value: unknown,
    isStudio: boolean,
    kind: NamingTypes.RecordKind?,
    facts: RecordTypes.KeyFacts?
): ViewTypes.Decoded
    if value == nil then
        return { kind = "absent" }
    end
    local record, problem: RecordTypes.Problem? = readRecord(value)
    if record == nil then
        return refuse(problem or "Corrupt", "the stored value is not a record of a known format")
    elseif mode == "unlocked" and isSessionRecord(record) then
        return refuse("OtherMode", "the record belongs to an instance of the session mode")
    elseif record.meta.erased ~= nil then
        return refuse("Erased", nil)
    end
    local prepared = prepareLoad(registry, record, isStudio, kind)
    if not prepared.ok then
        return refuse(prepared.reason or "Corrupt", prepared.detail)
    end
    for _, slice in prepared.data do
        deepFreeze(slice)
    end
    return {
        kind = "found",
        held = record.meta.owner.sessionId ~= nil,
        data = prepared.data,
        info = storedInfo(record, facts),
    }
end

return decodeView
