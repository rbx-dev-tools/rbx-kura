-- Warns once per server when it holds more records than its write budget can renew and release
-- (requirement E4, design 7.7, recipes "How many records a server can hold"). Every record held
-- costs one write a renewal period, and the server writes 60 + 40 x its players a minute: past
-- (60 + 40 x players) x period / 60 records, measured on the transaction bench, the renewals fall
-- behind (moves of value are refused with `NotConfirmed`) and a shutdown leaves records locked.
-- Nothing is refused: a server over the rule keeps every guarantee, and the warning says what the
-- game loses.
--
-- The rule is the recipe's, in writes a minute: a record renewed every `period` seconds costs
-- 60 / period of them, so a store of regions at 60 s counts as a sixth of a record at 10 s. The
-- reserve (`budgetReserve`) does not enter: it keeps a share of the experience's budget for the
-- game, which the recipe's measures include, and the rule is on the server's own rate.
--
-- The count is the server's, across every instance that shares its write window (`createBudget`):
-- a game with a store for its players and one for its worlds holds both on the same budget. The
-- instances are found through that window, the one table they share, kept here with weak keys so
-- nothing is kept for a window or an instance no one holds. With no budget port (a memory world)
-- the players cannot be read and nothing is warned.
--
-- Called when a load takes a record, and when a periodic save is deferred by the budget: players
-- leaving lower the rate, so a server that was under the rule may no longer be.
local BudgetFormat = require("../budget/BudgetFormat")
local LibraryFormat = require("../../libraries/LibraryFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("./SessionTypes")

type Acquired = { [string]: SessionTypes.Session }
-- Each instance of the server by the sessions it holds, with its renewal period.
type Server = { instances: { [Acquired]: number }, warned: boolean }

local byWindow: { [ServiceTypes.WriteWindow]: Server } = {}
setmetatable(byWindow, LibraryFormat.WEAK_KEYS)

local function warnCapacity(context: SessionTypes.Context)
    local services = context.services
    local window, port = services.writes, services.budget
    if window == nil or port == nil then
        return
    end
    local server = byWindow[window]
    if server == nil then
        local made: Server = { instances = {}, warned = false }
        setmetatable(made.instances, LibraryFormat.WEAK_KEYS)
        server = made
        byWindow[window] = server
    end
    local renew = context.times.renew
    server.instances[context.acquired] = renew
    if server.warned then
        return
    end
    local held, needed = 0, 0
    for acquired, period in server.instances do
        local count = 0
        for _ in acquired do
            count += 1
        end
        held += count
        needed += count * 60 / period
    end
    local players = port.players()
    local rate = BudgetFormat.SERVER_BASE + BudgetFormat.SERVER_PER_PLAYER * players
    if needed > rate + BudgetFormat.ROUNDING then
        server.warned = true
        local limit = math.floor(rate * renew / 60)
        services.report.count("records.overCapacity", 1)
        services.report.warn(
            `this server holds {held} records with {players} players, whose renewals take {math.floor(needed)} `
                .. `writes a minute, past the {rate} its writes allow ({limit} records renewed every {renew} s): `
                .. `moves of value will be refused and a shutdown will leave records locked `
                .. `(see "How many records a server can hold")`
        )
    end
end

return warnCapacity
