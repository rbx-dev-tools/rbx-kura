-- Every measurement of a run on the real service, in the order they are made. Those before the
-- cases need the runner's writes from outside the server, which only last the first minute and a
-- half of the task. The entries with no `run` are the open questions this route cannot answer, kept in the
-- list so that every report says so.
local RealTypes = require("./RealTypes")
local budgetRefill = require("./measurements/budgetRefill")
local callCosts = require("./measurements/callCosts")
local closedThreadResumed = require("./measurements/closedThreadResumed")
local filterAbsentAuthor = require("./measurements/filterAbsentAuthor")
local keyInfoInTransform = require("./measurements/keyInfoInTransform")
local keyThroughput = require("./measurements/keyThroughput")
local rerunCost = require("./measurements/rerunCost")
local savePathLargeRecord = require("./measurements/savePathLargeRecord")
local staleCacheCommit = require("./measurements/staleCacheCommit")
local startupBudgets = require("./measurements/startupBudgets")
local updateReadsCache = require("./measurements/updateReadsCache")
local versionPerWrite = require("./measurements/versionPerWrite")

local experienceBudget: RealTypes.Measurement = {
    name = "experienceBudget",
    question = "Q2",
    fake = "a request over the experience budget fails at once",
    skip = "not measured: it takes more than 300 requests in a minute to pass the experience budget",
}

local messagingAfterFreeze: RealTypes.Measurement = {
    name = "messagingAfterFreeze",
    question = "Q7",
    fake = "a message sent to a frozen server is lost, or delivered when it resumes: both are run",
    skip = "not measured: a Luau execution task cannot freeze the server it runs on",
}

local measurementList: { beforeCases: { RealTypes.Measurement }, afterCases: { RealTypes.Measurement } } = {
    beforeCases = { startupBudgets, updateReadsCache, staleCacheCommit, keyInfoInTransform, rerunCost },
    afterCases = {
        callCosts,
        versionPerWrite,
        keyThroughput,
        budgetRefill,
        experienceBudget,
        messagingAfterFreeze,
        filterAbsentAuthor,
        closedThreadResumed,
        savePathLargeRecord,
    },
}

return measurementList
