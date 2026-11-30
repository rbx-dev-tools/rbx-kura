-- Checks every invariant on the recorded history of one run and returns the report.
local InvariantTypes = require("./InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local checkActionCost = require("./checkActionCost")
local checkAudit = require("./checkAudit")
local checkConservation = require("./checkConservation")
local checkFrozenValue = require("./checkFrozenValue")
local checkLossless = require("./checkLossless")
local checkNaming = require("./checkNaming")
local checkOwnerWrites = require("./checkOwnerWrites")
local checkPlayersServed = require("./checkPlayersServed")
local checkReceipts = require("./checkReceipts")
local checkRefusedLoads = require("./checkRefusedLoads")
local checkRenewalBudget = require("./checkRenewalBudget")
local checkSavedOnKey = require("./checkSavedOnKey")
local checkSchema = require("./checkSchema")
local checkShutdown = require("./checkShutdown")
local checkStaleServing = require("./checkStaleServing")
local checkStoreRefusals = require("./checkStoreRefusals")
local checkTakeovers = require("./checkTakeovers")
local checkTeleports = require("./checkTeleports")
local checkTemplateOverwrite = require("./checkTemplateOverwrite")
local checkThreadErrors = require("./checkThreadErrors")
local checkTools = require("./checkTools")
local checkTransactions = require("./checkTransactions")
local measureDataLost = require("./measureDataLost")
local measureErroredWrites = require("./measureErroredWrites")
local readFacts = require("./readFacts")

local CHECKS: { InvariantTypes.Check } = {
    checkOwnerWrites,
    checkStaleServing,
    checkFrozenValue,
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
    checkAudit,
    checkNaming,
    checkRenewalBudget,
    checkTeleports,
    measureDataLost,
    checkLossless,
    measureErroredWrites,
    checkThreadErrors,
}

local function checkHistory(result: ScenarioTypes.RunResult): InvariantTypes.Report
    local report: InvariantTypes.Report = {
        violations = {},
        metrics = {
            staleWindows = {},
            maxStaleSeconds = 0,
            dataLostSeconds = 0,
            dataLostActions = 0,
            itemsLost = 0,
            coinsDuplicated = 0,
            coinsDestroyed = 0,
            coinsInTransit = 0,
            loads = 0,
            loadFailures = 0,
            maxLoadSeconds = 0,
            kicks = 0,
            maxShutdownSeconds = 0,
            shutdownsKilled = 0,
            erroredWrites = 0,
            erroredWritesRecognised = 0,
            recognisesOwnWrite = false,
            releasesMisreported = 0,
            releases = 0,
            threadErrors = 0,
            writeShare = 0,
            serverWriteShare = 0,
            throttled = 0,
        },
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
