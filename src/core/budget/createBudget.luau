-- The request budget of one server (requirement E3, design 23.4): what the library allows
-- itself to write, so that it never takes the share the game keeps for its own requests
-- (`budgetReserve`).
--
-- Two limits, because Roblox has two. The budget of the experience cannot be read from a server:
-- the library counts its own writes over the last minute against what the players of this server
-- bring, less the reserve. If every full server keeps to that, their sum keeps to it for the
-- experience. A server with few players measures itself against the base of the experience
-- instead (`EXPERIENCE_BASE`): its periodic saves are a third of what its players bring at most,
-- and the count of so few writes says nothing of the pressure on the experience. What holds its
-- renewals back is then what can be seen: a low server budget, or a throttle code.
-- The budgets of the server are read through the port (`GetRequestBudgetForRequestType`) before a
-- write that can wait, and left with the reserve of a few seconds of their rate.
--
-- A write that cannot wait is never held back, and is counted like the others. With no budget port
-- (a memory world) nothing can be read and nothing waits, except after a throttle code.
local BudgetFormat = require("./BudgetFormat")
local BudgetTypes = require("./BudgetTypes")
local ServiceTypes = require("../services/ServiceTypes")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")

local function createBudget(services: ServiceTypes.Services, reserve: number): BudgetTypes.Budget
    local clocks = services.clocks
    local port = services.budget
    -- The writes of the server and its pause, shared by every instance made over these services:
    -- two instances on one server (a kind of record each) must not each take the whole allowance.
    local shared: ServiceTypes.WriteWindow = services.writes or { sent = {}, pausedUntil = 0 }
    services.writes = shared
    -- The writes sent in each second of the window, by the second they left in.
    local sent = shared.sent

    local function used(): number
        local oldest = clocks.clock() - BudgetFormat.WINDOW_SECONDS
        local total = 0
        for second, count in sent do
            if second <= oldest then
                sent[second] = nil
            else
                total += count
            end
        end
        return total
    end

    local function allowance(): number
        if port == nil then
            return math.huge
        end
        local brought = BudgetFormat.WRITES_PER_PLAYER * port.players()
        return (1 - reserve) * math.max(brought, BudgetFormat.EXPERIENCE_BASE)
    end

    -- How long until enough writes left the window for one more to fit under `limit`.
    local function untilUnder(limit: number): number
        -- Pruned first, then listed: the clock moved since the caller's reading, and a second that
        -- left the window in between must not be listed after `used` dropped it (E3: the thread
        -- of a periodic save that raised here would leave the session without renewals).
        local left = used()
        local now = clocks.clock()
        if left + 1 <= limit then
            return 0
        end
        local seconds: { number } = {}
        for second in sent do
            table.insert(seconds, second)
        end
        table.sort(seconds)
        for _, second in seconds do
            left -= sent[second]
            if left + 1 <= limit then
                return second + BudgetFormat.WINDOW_SECONDS - now
            end
        end
        return BudgetFormat.WINDOW_SECONDS
    end

    local function serverIsLow(): boolean
        if port == nil then
            return false
        end
        local rate = BudgetFormat.SERVER_BASE + BudgetFormat.SERVER_PER_PLAYER * port.players()
        local floor = reserve * rate * BudgetFormat.SERVER_FLOOR_SECONDS / 60
        -- A committing UpdateAsync draws on these two budgets, one request of each, as measured on
        -- the real service (requirements section 0, `callCosts`).
        local left = math.min(port.available("UpdateAsync"), port.available("SetIncrementAsync"))
        return left - 1 < floor
    end

    local function waitFor(class: BudgetTypes.Class): number
        local share: number
        if class == "urgent" then
            return 0
        elseif class == "changed" then
            share = BudgetFormat.CHANGED_SHARE
        elseif class == "renewal" then
            share = BudgetFormat.RENEWAL_SHARE
        else
            return exhaustiveMatch(class)
        end
        local wait = shared.pausedUntil - clocks.clock()
        if wait <= 0 then
            -- A share of a rate is seldom a whole number in binary: 0.1 x 20 is a hair under 2.
            local limit = allowance() * share + BudgetFormat.ROUNDING
            if used() + 1 > limit then
                wait = untilUnder(limit)
            elseif serverIsLow() then
                wait = BudgetFormat.RECHECK_SECONDS
            else
                return 0
            end
        end
        return math.max(wait, BudgetFormat.LEAST_WAIT_SECONDS)
    end

    return {
        waitFor = waitFor,
        spend = function()
            local second = math.floor(clocks.clock())
            sent[second] = (sent[second] or 0) + 1
        end,
        throttled = function(level: BudgetTypes.ThrottleLevel)
            local seconds, jitter = BudgetFormat.EXPERIENCE_PAUSE_SECONDS, BudgetFormat.EXPERIENCE_PAUSE_JITTER
            if level == "server" then
                seconds, jitter = BudgetFormat.SERVER_PAUSE_SECONDS, BudgetFormat.SERVER_PAUSE_JITTER
            elseif level ~= "experience" then
                exhaustiveMatch(level)
            end
            local pause = seconds * (1 + jitter * services.random.next())
            shared.pausedUntil = math.max(shared.pausedUntil, clocks.clock() + pause)
            services.report.count(`budget.throttled.{level}`, 1)
        end,
        used = used,
        allowance = allowance,
    }
end

return createBudget
