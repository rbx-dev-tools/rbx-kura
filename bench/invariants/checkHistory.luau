-- Checks every invariant on the recorded history of one run and returns the report.
local InvariantTypes = require("./InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local checkActionCost = require("./checkActionCost")
local checkAudit = require("./checkAudit")
local checkAwayTimes = require("./checkAwayTimes")
local checkBudgetReserve = require("./checkBudgetReserve")
local checkConservation = require("./checkConservation")
local checkFreshJoins = require("./checkFreshJoins")
local checkLossless = require("./checkLossless")
local checkNaming = require("./checkNaming")
local checkOwnerWrites = require("./checkOwnerWrites")
local checkPasses = require("./checkPasses")
local checkPlayersServed = require("./checkPlayersServed")
local checkReceipts = require("./checkReceipts")
local checkRecords = require("./checkRecords")
local checkRefusedLoads = require("./checkRefusedLoads")
local checkRenewalBudget = require("./checkRenewalBudget")
local checkRestart = require("./checkRestart")
local checkSavedOnKey = require("./checkSavedOnKey")
local checkSchema = require("./checkSchema")
local checkShared = require("./checkShared")
local checkShutdown = require("./checkShutdown")
local checkStaleServing = require("./checkStaleServing")
local checkStoreRefusals = require("./checkStoreRefusals")
local checkSupport = require("./checkSupport")
local checkTakeovers = require("./checkTakeovers")
local checkTeleports = require("./checkTeleports")
local checkTemplateOverwrite = require("./checkTemplateOverwrite")
local checkThreadErrors = require("./checkThreadErrors")
local checkTools = require("./checkTools")
local checkTransactions = require("./checkTransactions")
local checkTwoStep = require("./checkTwoStep")
local checkValueMoves = require("./checkValueMoves")
local checkViews = require("./checkViews")
local emptyMetrics = require("./emptyMetrics")
local measureDataLost = require("./measureDataLost")
local measureErroredWrites = require("./measureErroredWrites")
local readFacts = require("./readFacts")

local CHECKS: { InvariantTypes.Check } = {
    checkOwnerWrites,
    checkStaleServing,
    checkValueMoves,
    checkTakeovers,
    checkConservation,
    checkTransactions,
    checkSavedOnKey,
    checkReceipts,
    checkTemplateOverwrite,
    checkShutdown,
    checkPlayersServed,
    checkActionCost,
    checkStoreRefusals,
    checkRefusedLoads,
    checkSchema,
    checkTools,
    checkFreshJoins,
    checkSupport,
    checkPasses,
    checkTwoStep,
    checkAudit,
    checkNaming,
    checkRecords,
    checkRenewalBudget,
    checkBudgetReserve,
    checkTeleports,
    checkRestart,
    checkViews,
    checkShared,
    checkAwayTimes,
    measureDataLost,
    checkLossless,
    measureErroredWrites,
    checkThreadErrors,
}

local function checkHistory(result: ScenarioTypes.RunResult): InvariantTypes.Report
    local report: InvariantTypes.Report = {
        violations = {},
        metrics = emptyMetrics(),
    }
    local facts = readFacts(result)
    for _, check in CHECKS do
        check(facts, report)
    end
    table.sort(report.violations, function(a: InvariantTypes.Violation, b: InvariantTypes.Violation): boolean
        if a.t ~= b.t then
            return a.t < b.t
        end
        return a.id .. a.rule .. a.detail < b.id .. b.rule .. b.detail
    end)
    return report
end

return checkHistory
