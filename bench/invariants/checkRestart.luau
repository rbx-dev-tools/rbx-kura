-- E8: a restart announced ahead of time loses nothing, and closes nothing before it comes. For a
-- server told of its restart:
--
--   1. every record it holds at the announcement is written by a call made within
--      `RESTART_CALL_SECONDS` of it, which lands within `RESTART_SAVE_SECONDS`;
--   2. every record it holds `RESTART_SAVE_LEAD_SECONDS` before the announced time is written
--      again the same way, unless a later announcement replaced the first;
--   3. a record it held at the announcement, whose player stayed, is still held at that second
--      save: a restart may come well after the time announced, and a server that released its
--      records early would leave the players who stayed with nothing saved until then.
--
-- A save is not judged when the server stopped, started to close or lost the record before its
-- window ended: the close and the release write the record themselves (E4, P4).
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimTypes = require("../sim/SimTypes")
local sortedKeys = require("../game/sortedKeys")

type Announced = { server: string, t: number, seq: number, restartAt: number, replaced: boolean }

-- The sequence number of the last event at or before `t`.
local function seqAt(events: { SimTypes.Event }, t: number): number
    local seq = 0
    for _, event in events do
        if event.t > t then
            break
        end
        seq = event.seq
    end
    return seq
end

local checkRestart: InvariantTypes.Check = function(facts, report)
    -- One renewal period before the announced time: the adapter's period, when it sets one.
    local lead = facts.adapter.renewSeconds or InvariantFormat.RESTART_SAVE_LEAD_SECONDS
    local announcements: { Announced } = {}
    local last: { [string]: Announced } = {}
    local loaded: { [string]: { [number]: boolean } } = {}
    -- When each server started to close, and when each player left each server.
    local closingAt: { [string]: number } = {}
    local leftAt: { [string]: { [number]: { number } } } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server == nil then
            continue
        end
        if event.kind == "restartAnnounced" then
            local earlier = last[server]
            if earlier ~= nil and earlier.restartAt - lead > event.t then
                earlier.replaced = true
            end
            local announced: Announced = {
                server = server,
                t = event.t,
                seq = event.seq,
                restartAt = event.t + (event.amount or 0),
                replaced = false,
            }
            last[server] = announced
            table.insert(announcements, announced)
        elseif event.kind == "loaded" and user ~= nil then
            loaded[server] = loaded[server] or {}
            loaded[server][user] = true
        elseif event.kind == "leave" and user ~= nil then
            leftAt[server] = leftAt[server] or {}
            leftAt[server][user] = leftAt[server][user] or {}
            table.insert(leftAt[server][user], event.t)
        elseif (event.kind == "shutdownStart" or event.kind == "crash") and closingAt[server] == nil then
            closingAt[server] = event.t
        end
    end

    local window = InvariantFormat.RESTART_SAVE_SECONDS
    -- Whether the server was still running, and not closing, until `t`.
    local function open(server: string, t: number): boolean
        local closing, ended = closingAt[server], facts.endedAt[server]
        return (closing == nil or closing > t) and (ended == nil or ended > t) and facts.restAt >= t
    end
    -- Whether the server wrote the record of `user` by a call made between `from` and
    -- `RESTART_CALL_SECONDS` after it, landed within `window` of `from`. A write called before
    -- `from` (a periodic save in flight at the announcement) is not a save for the restart, but the
    -- save of the restart waits for it: one call at a time per record. Both bounds then start from
    -- the landing of that write instead, which a call that met another write and ran its transform
    -- again makes later than one latency (2026-12-03, `restartAnnouncedSlowStore` seed 3).
    local function written(server: string, user: number, from: number): boolean
        local commits: { InvariantTypes.ProfileCommit } = facts.commits[facts.adapter.keyOf(user)] or {}
        local start = from
        for _, commit in commits do
            if commit.server == server and commit.calledAt < from and commit.t > start then
                start = commit.t
            end
        end
        for _, commit in commits do
            local called = commit.calledAt
            if
                commit.server == server
                and called >= from
                and called <= start + InvariantFormat.RESTART_CALL_SECONDS
                and commit.t <= start + window
            then
                return true
            end
        end
        return false
    end
    local function judge(announced: Announced, from: number, rule: string)
        local server = announced.server
        if not open(server, from + window) then
            return
        end
        local before, after = seqAt(facts.events, from), seqAt(facts.events, from + window)
        for _, player in sortedKeys(loaded[server] or {}) do
            local held = facts.holderAt(player, before) == server and facts.holderAt(player, after) == server
            if held and not written(server, player, from) then
                table.insert(report.violations, {
                    id = "E8",
                    rule = rule,
                    t = from,
                    server = server,
                    user = player,
                    detail = `no write of the record within {window} s`,
                })
            end
        end
    end

    for _, announced in announcements do
        local server = announced.server
        judge(announced, announced.t, "a record was not saved when the restart was announced")
        local second = announced.restartAt - lead
        if announced.replaced or second <= announced.t then
            continue
        end
        judge(announced, second, "a record was not saved again as the announced restart neared")
        if not open(server, second) then
            continue
        end
        local atSecond = seqAt(facts.events, second)
        for _, player in sortedKeys(loaded[server] or {}) do
            local stayed = true
            local departures: { number } = if leftAt[server] ~= nil then leftAt[server][player] or {} else {}
            for _, t in departures do
                stayed = stayed and not (t >= announced.t and t <= second)
            end
            local heldBefore = facts.holderAt(player, announced.seq) == server
            if stayed and heldBefore and facts.holderAt(player, atSecond) ~= server then
                table.insert(report.violations, {
                    id = "E8",
                    rule = "a server released a record before its announced restart came",
                    t = second,
                    server = server,
                    user = player,
                    detail = "the player stayed: nothing they do is saved until the server really restarts",
                })
            end
        end
    end
end

return checkRestart
