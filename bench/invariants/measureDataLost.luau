-- Data lost: progress the player was shown and that is gone at the next load, or at rest.
--
-- Progress is the count of earns, which only goes up while a player plays. What the real player
-- saw is the highest count reached on the server the player was really on (what a server did
-- behind the player's back does not count). A load that starts below that count lost the
-- difference; so does the final stored profile. The loss is given in actions and in seconds of
-- play: from the moment the surviving count was reached to the last earn the player saw.
local InvariantTypes = require("./InvariantTypes")
local sortedKeys = require("../game/sortedKeys")

type Seen = { count: number, at: number, reachedAt: { [number]: number } }

local measureDataLost: InvariantTypes.Check = function(facts, report)
    local seen: { [number]: Seen } = {}
    local metrics = report.metrics

    local function compare(user: number, held: number)
        local state = seen[user]
        if state == nil or held >= state.count then
            return
        end
        local survivedAt = state.reachedAt[held] or state.reachedAt[held + 1] or state.at
        metrics.dataLostActions = math.max(metrics.dataLostActions, state.count - held)
        metrics.dataLostSeconds = math.max(metrics.dataLostSeconds, state.at - survivedAt)
        state.count = held
    end

    for _, event in facts.events do
        local user, amount = event.user, event.amount
        if user and (facts.erasedAt[user] == event.seq or facts.freshJoins[event.seq]) then
            -- Erased, or cleared by a join under `freshOnJoin`, on purpose: not lost data.
            seen[user] = nil
        elseif user and amount and not event.ghost then
            if event.kind == "loaded" then
                compare(user, amount)
                local state: Seen = seen[user] or { count = amount, at = event.t, reachedAt = {} }
                seen[user] = state
                state.count = amount
                state.reachedAt[amount] = event.t
            elseif event.kind == "earn" then
                local state: Seen = seen[user] or { count = amount, at = event.t, reachedAt = {} }
                seen[user] = state
                state.count = amount
                state.at = event.t
                state.reachedAt[amount] = event.t
            end
        end
    end
    for _, user in sortedKeys(seen) do
        local data = facts.finalProfiles[user]
        compare(user, if data then data.earned else 0)
    end
end

return measureDataLost
