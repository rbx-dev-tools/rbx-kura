-- What the writes of the core's sessions carried in one run, for the share of renewals that change
-- nothing (docs/bench.md, "Empty renewals"). The core counts each write it sends as
-- `saves.empty`, `saves.changed`, `saves.asked` or `saves.release` (`saveSession`); the bench writes each count to
-- the log of its server as `count: <name> <amount>`.
--
-- The minutes of the sessions come from the commits of the history, since not every story records
-- its loads: a session renews its key at least every few periods, so the commits of one server to
-- one player key (`u<digits>`) with no gap longer than `GAP_SECONDS` are one held session, from its
-- first commit (the load) to its last (the release).
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local SweepTypes = require("./SweepTypes")

-- Longer than a renewal stretched by the budget (E3) and shorter than any absence in the stories.
local GAP_SECONDS = 120

type Span = { first: number, last: number }

local function countSaves(result: ScenarioTypes.RunResult): SweepTypes.SaveTally
    local tally: SweepTypes.SaveTally = { empty = 0, changed = 0, asked = 0, release = 0, sessionMinutes = 0 }
    for _, server in result.world.servers do
        for _, line in server.log do
            local name, amount = string.match(line, "^count: saves%.(%a+) (%d+)$")
            local value = tonumber(amount) or 0
            if name == "empty" then
                tally.empty += value
            elseif name == "changed" then
                tally.changed += value
            elseif name == "asked" then
                tally.asked += value
            elseif name == "release" then
                tally.release += value
            end
        end
    end
    local spans: { [string]: Span } = {}
    local function close(span: Span)
        tally.sessionMinutes += (span.last - span.first) / 60
    end
    for _, event in result.world.history.events do
        local key = event.key
        if event.kind == "commit" and key ~= nil and string.match(key, "^u%d+$") ~= nil then
            local pair = `{event.server or "-"}/{event.store or "-"}/{key}`
            local span = spans[pair]
            if span ~= nil and event.t - span.last <= GAP_SECONDS then
                span.last = event.t
            else
                if span ~= nil then
                    close(span)
                end
                spans[pair] = { first = event.t, last = event.t }
            end
        end
    end
    for _, span in spans do
        close(span)
    end
    return tally
end

return countSaves
