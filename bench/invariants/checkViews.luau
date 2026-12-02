-- A17: a view reads a record without taking it, never writes it, never shows a state the key did
-- not hold, and never delays a load. Read from the events the scenario records around each view:
--
--   viewStart, view   a server asks the library for a view of a player's record, and the answer:
--                     `result` "ok" or the refusal, `detail` "absent", "held" or "free", `value`
--                     the game's data it showed
--   commit            what the key held, and from when
--   loadStart         a server starts loading the player's record
--   queued            a request of a server waited for the server's budget
--
-- Three rules. A record that servers viewed and none ever started to load is never written: no
-- server writes for a view. (A record that is played is written by its holders and by the modules
-- of the others, which `checkOwnerWrites` judges.) A view answers a state the key held between
-- `VIEW_STALE_SECONDS` before the view was asked and its answer: the same data and the same mark
-- (no record, a holder, no holder), so a view never shows a state that was never saved. A server
-- whose library views never makes a read wait in its queue: views stop at the floor the loads
-- need, so no load waits behind them.
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SessionFormat = require("../../src/core/session/SessionFormat")
local SimTypes = require("../sim/SimTypes")
local createTemplate = require("../game/createTemplate")
local readGameData = require("../game/readGameData")
local stableEncode = require("../fakes/stableEncode")

type State = { exists: boolean, held: boolean, text: string }

local checkViews: InvariantTypes.Check = function(facts, report)
    -- A holder's save trails its memory by one renewal period: the adapter's, when it sets one.
    local staleSeconds = InvariantFormat.VIEW_STALE_SECONDS
        + (facts.adapter.renewSeconds or SessionFormat.RENEW_PERIOD_SECONDS)
        - SessionFormat.RENEW_PERIOD_SECONDS
    local function breach(event: SimTypes.Event, rule: string, detail: string, user: number?)
        table.insert(report.violations, {
            id = "A17",
            rule = rule,
            t = event.t,
            server = event.server,
            user = user or event.user,
            detail = detail,
        })
    end

    -- A key with no player data yet (a record write 1 created) is viewed with the defaults.
    local template = stableEncode(readGameData(createTemplate()))
    local function stateOf(commit: InvariantTypes.ProfileCommit?): State
        if commit == nil then
            return { exists = false, held = false, text = "" }
        end
        local text = if commit.dataText == "" then template else commit.dataText
        return { exists = true, held = commit.stored.holder ~= nil, text = text }
    end

    -- The states a key held at some instant from `from` to `to`.
    local function statesBetween(key: string, from: number, to: number): { State }
        local states: { State } = {}
        local before: InvariantTypes.ProfileCommit? = nil
        local commits: { InvariantTypes.ProfileCommit } = facts.commits[key] or {}
        for _, commit in commits do
            if commit.t <= from then
                before = commit
            elseif commit.t <= to then
                table.insert(states, stateOf(commit))
            end
        end
        table.insert(states, stateOf(before))
        return states
    end

    local started: { [string]: SimTypes.Event } = {}
    -- The records some server viewed and the players some server started to load, so far.
    local viewed: { [number]: boolean } = {}
    local loaded: { [number]: boolean } = {}
    local viewers: { [string]: boolean } = {}
    for _, event in facts.events do
        local server, user = event.server, event.user
        if server == nil then
            continue
        end
        local commit = facts.commitAt[event.seq]
        if commit ~= nil and commit.user ~= nil then
            if viewed[commit.user] and not loaded[commit.user] then
                breach(event, "a write to a record that was only ever viewed", `to {commit.key}`, commit.user)
            end
        elseif event.kind == "queued" and viewers[server] and event.id == "GetAsync" then
            breach(event, "a read waited for the budget on a server that views", `{event.amount or 0} s`)
        end
        if user == nil then
            continue
        end

        if event.kind == "loadStart" then
            loaded[user] = true
        elseif event.kind == "viewStart" and event.id ~= nil then
            viewed[user] = true
            viewers[server] = true
            started[event.id] = event
        elseif event.kind == "view" and event.id ~= nil and event.result == "ok" then
            local start = started[event.id]
            local from = if start ~= nil then start.t else event.t
            local seen: State = {
                exists = event.detail ~= "absent",
                held = event.detail == "held",
                text = if event.value ~= nil then stableEncode(readGameData(event.value)) else "",
            }
            local matched = false
            for _, state in statesBetween(facts.adapter.keyOf(user), from - staleSeconds, event.t) do
                if
                    state.exists == seen.exists
                    and state.held == seen.held
                    and (state.text == seen.text or not seen.exists)
                then
                    matched = true
                    break
                end
            end
            if not matched then
                breach(event, "a view showed a state the key did not hold", `{event.detail}: {seen.text}`)
            end
        end
    end
end

return checkViews
