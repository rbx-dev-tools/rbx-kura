-- The views of one instance (requirement A17, design 29.1): `viewAsync`. A record this server
-- holds is answered from memory first, with no request (`viewHeld`). Otherwise a view this server
-- read less than `ViewFormat.SECONDS` ago is answered again, the calls for one record that come while its
-- read is in flight wait on that one read (`createGate`, woken through the tasks port, E12), and
-- only then is the key read (`readView`). The answer of a read that answered is kept, a refusal of
-- the record included; the oldest leaves once `ViewFormat.ENTRIES` are kept. A read that failed and a
-- view refused before its read are not kept. The declarations are sealed before the first view, as
-- before the first load (`sealOrRefuse`).
local KuraTypes = require("../../KuraTypes")
local LibraryTypes = require("../../libraries/LibraryTypes")
local SessionTypes = require("../session/SessionTypes")
local ViewFormat = require("./ViewFormat")
local ViewTypes = require("./ViewTypes")
local createGate = require("../../libraries/createGate")
local elapsedSince = require("../../libraries/elapsedSince")
local kindOf = require("../naming/kindOf")
local nameRecord = require("../naming/nameRecord")
local readStamp = require("../../libraries/readStamp")
local readView = require("./readView")
local safeCall = require("../../libraries/safeCall")
local sealOrRefuse = require("../session/sealOrRefuse")
local viewHeld = require("./viewHeld")

type Result = KuraTypes.Result<KuraTypes.View>

local function createViews(context: SessionTypes.Context): (id: KuraTypes.Id) -> Result
    local services = context.services
    local clocks = services.clocks
    local views: ViewTypes.Views = { entries = {}, count = 0, ranks = 0, inFlight = {}, reads = {}, pausedUntil = 0 }

    local function keep(path: string, result: Result, at: LibraryTypes.Stamp)
        if views.entries[path] == nil then
            views.count += 1
        end
        views.ranks += 1
        views.entries[path] = { result = result, at = at, rank = views.ranks }
        while views.count > ViewFormat.ENTRIES do
            local oldest: string? = nil
            local oldestRank = math.huge
            for kept, entry in views.entries do
                if entry.rank < oldestRank then
                    oldest, oldestRank = kept, entry.rank
                end
            end
            if oldest == nil then
                break
            end
            views.entries[oldest] = nil
            views.count -= 1
        end
    end

    return function(id: KuraTypes.Id): Result
        local session = context.held[id]
        if session ~= nil then
            return { ok = true, value = viewHeld(context, session) }
        elseif sealOrRefuse(context, `the first view, of {id}`) then
            -- Sealed before the first view as before the first load (design 30.6): declarations that
            -- cannot work together raise in Studio and in tests, and refuse every view on a live
            -- server before any read.
            return {
                ok = false,
                reason = "MigrationFailed",
                detail = "the declarations of the slices cannot work together",
            }
        end
        local name = nameRecord(context.naming, id, services.server.isStudio)
        local path = name.store .. "/" .. name.key
        local entry = views.entries[path]
        if entry ~= nil and elapsedSince(entry.at, clocks) < ViewFormat.SECONDS then
            return entry.result
        end
        local flight = views.inFlight[path]
        if flight ~= nil then
            return flight.awaitAsync()
        end
        local gate = createGate<<Result>>(services.tasks.resume)
        views.inFlight[path] = gate
        local at = readStamp(clocks)
        -- The gate must open whatever happens, or the callers waiting on it would wait for ever.
        local failure, result, answered = safeCall(readView, context, views, name, kindOf(id))
        views.inFlight[path] = nil
        local answer: Result
        if failure ~= nil then
            context.raise(`a view of {name.key} raised: {failure.traceback}`)
            local detail: unknown = failure.message
            answer = { ok = false, reason = "ReadFailed", detail = detail }
        else
            answer = result
            if answered then
                keep(path, answer, at)
            end
        end
        gate.open(answer)
        return answer
    end
end

return createViews
