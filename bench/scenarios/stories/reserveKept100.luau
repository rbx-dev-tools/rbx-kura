local ScenarioTypes = require("../ScenarioTypes")
local createReserveStory = require("./createReserveStory")

local scenario: ScenarioTypes.Scenario = {
    name = "reserveKept100",
    summary = "A server of 100 players whose game makes its own requests, with a reserve of 0.7, under which the renewals must stretch: "
        .. "the library never writes more than the reserve leaves it, and no request is throttled.",
    proves = { "E3", "E6" },
    needs = {},
    lossless = true,
    run = createReserveStory(100, 0.7),
}

return scenario
