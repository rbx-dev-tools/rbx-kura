-- The write of a shared key (design 34.4): the operations of one call, grouped by writer, run in
-- `seq` order on what the key holds, each applied at most once. Pure: the service may run it again
-- on a newer value, and every run answers from that value alone.
--
-- Answers the new stored form (nil when nothing changed: the call then writes nothing) and the
-- answer of each operation by "<writer>#<seq>":
--
-- 1. `seq` at or below the writer's in the log: applied before; its answer is the refusal the log
--    keeps for it, or applied.
-- 2. The writer is not in the log, the operation may have been sent before, and `floor` is above
--    the version it had seen: it may have landed and its writer been evicted since. `unknown`,
--    not applied.
-- 3. Otherwise it runs (`runShared`), and the next operation runs on what it left.
--
-- A writer that wrote keeps its highest `seq`, the new version, and the refusals above the
-- highest `ack` of the call: those its owner may still ask for. Past `maxWriters`, the oldest writers by version go and `floor` keeps the newest of them.
-- A key that is not a shared record refuses every operation with `Corrupt`, an erased key with
-- `Erased`, and neither is written.
local Kura = require("./roblox_packages/Kura")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local readSharedKey = require("./readSharedKey")
local runShared = require("./runShared")
local deepCopy = Kura.internal.deepCopy
local fillFromDefault = Kura.internal.fillFromDefault
local sortedKeys = Kura.internal.sortedKeys

type Answers = { [string]: SharedTypes.Answer }

local function refuseAll(sent: { SharedTypes.Sent }, refusal: SharedTypes.Refusal): Answers
    local answers: Answers = {}
    for _, operation in sent do
        answers[`{operation.writer}#{operation.seq}`] = { kind = "refused", refusal = refusal }
    end
    return answers
end

local function evict(stored: SharedTypes.Stored, maxWriters: number)
    local count = 0
    for _ in stored.writers do
        count += 1
    end
    while count > maxWriters do
        local oldest: string? = nil
        for _, writer in sortedKeys(stored.writers) do
            if oldest == nil or stored.writers[writer].at < stored.writers[oldest].at then
                oldest = writer
            end
        end
        if oldest == nil then
            return
        end
        stored.floor = math.max(stored.floor, stored.writers[oldest].at)
        stored.writers[oldest] = nil
        count -= 1
    end
end

local function sharedTransform(
    value: unknown,
    sent: { SharedTypes.Sent },
    rules: SharedTypes.Rules
): (SharedTypes.Stored?, Answers)
    local read, problem = readSharedKey(value)
    if problem ~= nil then
        return nil, refuseAll(sent, { reason = "Corrupt", detail = problem })
    elseif read ~= nil and read.erased then
        return nil, refuseAll(sent, { reason = "Erased", detail = nil })
    end
    local stored: SharedTypes.Stored = if read ~= nil
        then read
        else { shared = SharedFormat.FORMAT, version = 0, data = nil, writers = {}, floor = 0 }
    -- Filled deep, as a shared value always was (design 34.2): no player sells an item out of it.
    local data = if stored.data == nil
        then deepCopy(rules.default)
        else fillFromDefault(stored.data, rules.default, true)
    local version = stored.version + 1

    local byWriter: { [string]: { SharedTypes.Sent } } = {}
    for _, operation in sent do
        local list = byWriter[operation.writer] or {}
        byWriter[operation.writer] = list
        table.insert(list, operation)
    end
    local answers: Answers = {}
    local changed = false
    for _, writer in sortedKeys(byWriter) do
        local list = byWriter[writer]
        table.sort(list, function(a: SharedTypes.Sent, b: SharedTypes.Sent): boolean
            return a.seq < b.seq
        end)
        local log = stored.writers[writer]
        local highest = if log ~= nil then log.seq else 0
        -- The refusals its owner may still ask for: above the highest `ack` the call carries.
        local ack = 0
        for _, operation in list do
            ack = math.max(ack, operation.ack)
        end
        local refused: { [string]: SharedTypes.Refusal } = {}
        if log ~= nil then
            for seq, refusal in log.refused do
                local number = tonumber(seq)
                if number ~= nil and number > ack then
                    refused[seq] = refusal
                end
            end
        end
        local wrote = false
        for _, operation in list do
            local id, seq = `{writer}#{operation.seq}`, tostring(operation.seq)
            if log ~= nil and operation.seq <= log.seq then
                local before = log.refused[seq]
                answers[id] = if before ~= nil then { kind = "refused", refusal = before } else { kind = "applied" }
            elseif log == nil and operation.retry and stored.floor > operation.seen then
                answers[id] = { kind = "unknown", floor = stored.floor }
            else
                local new, refusal = runShared(rules, data, operation.operation, operation.args)
                if refusal ~= nil then
                    refused[seq] = refusal
                    answers[id] = { kind = "refused", refusal = refusal }
                else
                    data = new
                    answers[id] = { kind = "applied" }
                end
                highest = math.max(highest, operation.seq)
                wrote = true
            end
        end
        if wrote then
            stored.writers[writer] = { seq = highest, at = version, refused = refused }
            changed = true
        end
    end
    if not changed then
        return nil, answers
    end
    stored.version = version
    stored.data = data
    evict(stored, rules.maxWriters)
    return stored, answers
end

return sharedTransform
