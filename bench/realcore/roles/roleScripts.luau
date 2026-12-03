-- What each role plays, in order. A, B and C first add to one shared counter at once, which C then
-- reads (`shared`). A and B play every other scenario against each other; C plays the trade alone,
-- then joins as the second taker of `crashTakeover`. All three then hold records of their own for
-- the `renewals` measurement, at the same time, which is the last thing C does: its task ends on a
-- release, in its main thread (`runRole`). D measures the budgets, E plays the support tools while F
-- asks them of the record E holds. `needs` is the time a script may take, in seconds: a role skips a script when its
-- task has less left.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")
local budgetHolder = require("./budgetHolder")
local crashHolder = require("./crashHolder")
local crashTaker = require("./crashTaker")
local erroredHolder = require("./erroredHolder")
local erroredTaker = require("./erroredTaker")
local handoffHolder = require("./handoffHolder")
local handoffTaker = require("./handoffTaker")
local leaseHolder = require("./leaseHolder")
local renewalsHolder = require("./renewalsHolder")
local requestHolder = require("./requestHolder")
local requestTaker = require("./requestTaker")
local sharedReader = require("./sharedReader")
local sharedWriter = require("./sharedWriter")
local supportHolder = require("./supportHolder")
local supportTaker = require("./supportTaker")
local taskEndHolder = require("./taskEndHolder")
local taskEndWatcher = require("./taskEndWatcher")
local tradeHolder = require("./tradeHolder")
local unlockedReader = require("./unlockedReader")
local unlockedWriter = require("./unlockedWriter")
local viewHolder = require("./viewHolder")
local viewWatcher = require("./viewWatcher")

local roleScripts: { [string]: { CoreRunTypes.RoleScript } } = {
    A = {
        { scenario = CoreRunFormat.SHARED, needs = 15, run = sharedWriter },
        { scenario = "handoff", needs = 20, run = handoffHolder },
        { scenario = "releaseRequest", needs = 45, run = requestHolder },
        { scenario = "erroredSave", needs = 25, run = erroredHolder },
        { scenario = "view", needs = 20, run = viewHolder },
        { scenario = "unlocked", needs = 20, run = unlockedWriter },
        { scenario = "leaseUnconfirmed", needs = 30, run = leaseHolder },
        { scenario = "crashTakeover", needs = 100, run = crashHolder },
        { scenario = CoreRunFormat.RENEWALS, needs = 60, run = renewalsHolder },
        { scenario = CoreRunFormat.TASK_END, needs = 10, run = taskEndHolder },
    },
    B = {
        { scenario = CoreRunFormat.SHARED, needs = 15, run = sharedWriter },
        { scenario = "handoff", needs = 26, run = handoffTaker },
        { scenario = "releaseRequest", needs = 48, run = requestTaker },
        { scenario = "erroredSave", needs = 28, run = erroredTaker },
        { scenario = "view", needs = 20, run = viewWatcher },
        { scenario = "unlocked", needs = 20, run = unlockedReader },
        { scenario = "crashTakeover", needs = 100, run = crashTaker },
        { scenario = CoreRunFormat.RENEWALS, needs = 60, run = renewalsHolder },
        { scenario = CoreRunFormat.TASK_END, needs = 50, run = taskEndWatcher },
    },
    C = {
        { scenario = CoreRunFormat.SHARED, needs = 15, run = sharedWriter },
        { scenario = CoreRunFormat.SHARED, needs = 30, run = sharedReader },
        { scenario = "trade", needs = 60, run = tradeHolder },
        { scenario = "crashTakeover", needs = 100, run = crashTaker },
        { scenario = CoreRunFormat.RENEWALS, needs = 60, run = renewalsHolder },
    },
    D = {
        { scenario = CoreRunFormat.BUDGET_HOLD, needs = 250, run = budgetHolder },
    },
    E = {
        { scenario = "support", needs = 100, run = supportHolder },
    },
    F = {
        { scenario = "support", needs = 50, run = supportTaker },
    },
}

return roleScripts
