-- Every Studio scenario, in the order `lune run studio -- plan all` lists them (docs/studio.md).
local StudioTypes = require("./StudioTypes")
local clientView = require("./scenarios/clientView")
local closeSaves = require("./scenarios/closeSaves")
local crowd = require("./scenarios/crowd")
local devChecks = require("./scenarios/devChecks")
local rejoin = require("./scenarios/rejoin")
local returnVisit = require("./scenarios/returnVisit")
local slowLeave = require("./scenarios/slowLeave")
local teleport = require("./scenarios/teleport")

local scenarios: { StudioTypes.Scenario } = {
    rejoin,
    slowLeave,
    closeSaves,
    crowd,
    devChecks,
    clientView,
    teleport,
    returnVisit,
}

return scenarios
