-- A20: the time away a session is told comes from the stamps of the data store service, never
-- from a server's clock. Judged on the scenarios that ask for it (an `awayWatch` event, recorded by
-- `awayTimeSkewedClocks`), from the `loaded` events of a library with the capability `awayTime`,
-- whose `value` holds what the session was told (`AdapterTypes.AwayTimes`):
--
--   commit   what the key held, and when: the service stamps a write with the true time, to the
--            millisecond, whatever the clock of the server that made it
--
-- The truth is read from the commits alone. An owner write is a commit that changed the record's
-- last session (`lastSession`, written by a save of the holder and by nothing else); the acquiring
-- write is the last commit at or before the stamp the session gives as `loaded`. Three rules:
--
--   - a time away is never under the gap between the last owner write and the acquiring write;
--   - it is over that gap by one renewal period at most (`AWAY_OVER_SECONDS`);
--   - it is absent only when the record could not say: a session that gave no stamp, or one whose
--     previous session (the epoch before) never wrote as owner.
--
-- The servers of the scenario read clocks an hour apart, so a time away computed from `written.at`
-- or any server's `os.time` breaks the first two rules by an hour.
local AdapterTypes = require("../adapters/AdapterTypes")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")
local asTable = require("../../src/libraries/asTable")

local function stampOf(commit: InvariantTypes.ProfileCommit): number
    return math.floor((SimFormat.EPOCH_SECONDS + commit.t) * 1000) / 1000
end

local function sameLast(a: AdapterTypes.LastSession?, b: AdapterTypes.LastSession?): boolean
    if a == nil or b == nil then
        return a == b
    end
    return a.session == b.session and a.revision == b.revision
end

local function readTimes(value: unknown): AdapterTypes.AwayTimes?
    local fields = asTable(value)
    if fields == nil then
        return nil
    end
    local away, loaded, last = fields.awaySeconds, fields.loaded, fields.lastOwnerWrite
    return {
        awaySeconds = if type(away) == "number" then away else nil,
        loaded = if type(loaded) == "number" then loaded else nil,
        lastOwnerWrite = if type(last) == "number" then last else nil,
    }
end

local checkAwayTimes: InvariantTypes.Check = function(facts, report)
    local watched = false
    for _, event in facts.events do
        if event.kind == "awayWatch" then
            watched = true
            break
        end
    end
    if not watched then
        return
    end
    local function breach(event: SimTypes.Event, rule: string, detail: string)
        table.insert(report.violations, {
            id = "A20",
            rule = rule,
            t = event.t,
            server = event.server,
            user = event.user,
            detail = detail,
        })
    end
    local tolerance = InvariantFormat.AWAY_STAMP_SECONDS

    for _, event in facts.events do
        local user = event.user
        local times = if event.kind == "loaded" then readTimes(event.value) else nil
        if user == nil or times == nil then
            continue
        end
        local loaded = times.loaded
        if loaded == nil then
            breach(event, "a session that took a record gave no stamp of its acquiring write", "no `loaded`")
            continue
        end
        local commits: { InvariantTypes.ProfileCommit } = facts.commits[facts.adapter.keyOf(user)] or {}
        local acquiring: InvariantTypes.ProfileCommit? = nil
        local lastOwner: InvariantTypes.ProfileCommit? = nil
        local previous: AdapterTypes.LastSession? = nil
        local ownerEpochs: { [number]: boolean } = {}
        for _, commit in commits do
            local stamp = stampOf(commit)
            if stamp > loaded + tolerance / 2 then
                break
            end
            acquiring = commit
            local last = commit.stored.lastSession
            if not sameLast(last, previous) then
                ownerEpochs[commit.stored.epoch or -1] = true
                if stamp < loaded - tolerance / 2 then
                    lastOwner = commit
                end
            end
            previous = last
        end
        if acquiring == nil then
            breach(event, "a session gave an acquiring stamp no write of the key has", `{loaded}`)
            continue
        end
        local epoch = acquiring.stored.epoch or 0
        local away = times.awaySeconds
        if away == nil then
            if ownerEpochs[epoch - 1] then
                breach(event, "no time away although the session before wrote as owner", `epoch {epoch}`)
            end
            continue
        end
        if lastOwner == nil then
            breach(event, "a time away with no owner write before the acquisition", `{away} s`)
            continue
        end
        local gap = loaded - stampOf(lastOwner)
        if away < gap - tolerance then
            breach(event, "a time away under the gap between the service's stamps", `{away} s for {gap} s`)
        elseif away > gap + (facts.adapter.renewSeconds or InvariantFormat.AWAY_OVER_SECONDS) + tolerance then
            breach(event, "a time away over the gap by more than a renewal period", `{away} s for {gap} s`)
        end
    end
end

return checkAwayTimes
