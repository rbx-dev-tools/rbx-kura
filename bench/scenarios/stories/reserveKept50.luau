local ScenarioTypes = require("../ScenarioTypes")
local createReserveStory = require("./createReserveStory")

local scenario: ScenarioTypes.Scenario = {
    name = "reserveKept50",
    summary = "A server of 50 players whose game makes its own requests, with the default reserve of half: "
        .. "the library never writes more than the reserve leaves it, and no request is throttled.",
    proves = { "E3", "E6" },
    needs = {},
    lossless = true,
    run = createReserveStory(50, 0.5),
}

return scenario
