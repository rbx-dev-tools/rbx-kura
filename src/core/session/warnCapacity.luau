-- Warns once per server when it holds more records than its write budget can renew and release
-- (requirement E4, design 7.7, recipes "How many records a server can hold"). Every record held
-- costs one write a renewal period, and the server writes 60 + 40 x its players a minute: past
-- (60 + 40 x players) x period / 60 records, measured on the transaction bench, the renewals fall
-- behind (moves of value are refused with `NotConfirmed`) and a shutdown leaves records locked.
-- Nothing is refused: a server over the rule keeps every guarantee, and the warning says what the
-- game loses.
--
-- The count is the server's, across every instance that shares its write window (`createBudget`):
-- a game with a store for its players and one for its worlds holds both on the same budget. The
-- instances are found through that window, the one table they share, kept here with weak keys so
-- nothing is kept for a window or an instance no one holds. With no budget port (a memory world)
-- the players cannot be read and nothing is warned.
local BudgetFormat = require("../budget/BudgetFormat")
local LibraryFormat = require("../../libraries/LibraryFormat")
local ServiceTypes = require("../services/ServiceTypes")
local SessionTypes = require("./SessionTypes")

type Acquired = { [string]: SessionTypes.Session }
type Server = { instances: { [Acquired]: boolean }, warned: boolean }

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
    server.instances[context.acquired] = true
    if server.warned then
        return
    end
    local held = 0
    for acquired in server.instances do
        for _ in acquired do
            held += 1
        end
    end
    local players = port.players()
    local rate = BudgetFormat.SERVER_BASE + BudgetFormat.SERVER_PER_PLAYER * players
    local limit = math.floor(rate * context.times.renew / 60)
    if held > limit then
        server.warned = true
        services.report.count("records.overCapacity", 1)
        services.report.warn(
            `this server holds {held} records with {players} players, past the {limit} its writes can `
                .. `renew every {context.times.renew} s and release at shutdown: moves of value will be `
                .. `refused and a shutdown will leave records locked (see "How many records a server can hold")`
        )
    end
end

return warnCapacity
