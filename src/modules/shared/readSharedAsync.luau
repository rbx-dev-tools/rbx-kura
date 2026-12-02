-- `readAsync` (design 34.2): the value this server saw less than `readSeconds` ago, or one read
-- without the cache (`getFresh`), which every caller in flight for the key shares. An absent key
-- reads as the default; an erased one answers `Erased`, a value that is not a shared record
-- `Corrupt`, and a read that raised `ReadFailed`.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SharedFormat = require("./SharedFormat")
local SharedTypes = require("./SharedTypes")
local createGate = require("../../libraries/createGate")
local readSharedKey = require("./readSharedKey")
local rememberKey = require("./rememberKey")
local safeCall = require("../../libraries/safeCall")

type Answer = PlayerDataTypes.Result<unknown>

local function answerOf(seen: SharedTypes.Seen): Answer
    if seen.erased then
        return { ok = false, reason = "Erased" }
    end
    return { ok = true, value = seen.data }
end

local function fetch(state: SharedTypes.State, sharedId: string, key: string): Answer
    local services = state.host.services
    local value: unknown = nil
    local failure = safeCall(function()
        value = services.dataStores.getFresh(state.store, key)
    end)
    if failure ~= nil then
        return { ok = false, reason = "ReadFailed", detail = failure.message }
    end
    local stored, problem = readSharedKey(value)
    if problem ~= nil then
        return { ok = false, reason = "Corrupt", detail = problem }
    end
    return answerOf(rememberKey(state, sharedId, stored or {
        shared = SharedFormat.FORMAT,
        version = 0,
        data = nil,
        writers = {},
        floor = 0,
    }))
end

local function readSharedAsync(state: SharedTypes.State, sharedId: string): Answer
    local services = state.host.services
    local key = state.keyOf(sharedId)
    local seen = state.seen[sharedId]
    if seen ~= nil and services.clocks.clock() - seen.at < state.limits.readSeconds then
        return answerOf(seen)
    end
    local inFlight = state.reading[sharedId]
    if inFlight ~= nil then
        return inFlight.await()
    end
    local gate = createGate<<Answer>>(services.tasks.resume)
    state.reading[sharedId] = gate
    local answer = fetch(state, sharedId, key)
    state.reading[sharedId] = nil
    gate.open(answer)
    return answer
end

return readSharedAsync
