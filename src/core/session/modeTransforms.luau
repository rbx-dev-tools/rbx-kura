-- The writes of a mode (design 18.2, requirement C3): the mode is the component that builds write
-- 1 and write 2. `session` takes, renews and releases an owner (sections 6 to 8); `unlocked`
-- writes complete states with no owner.
local ControlTypes = require("../control/ControlTypes")
local SessionTypes = require("./SessionTypes")
local acquireTransform = require("./acquireTransform")
local acquireUnlocked = require("./acquireUnlocked")
local exhaustiveMatch = require("../../libraries/exhaustiveMatch")
local saveTransform = require("./saveTransform")
local saveUnlocked = require("./saveUnlocked")

local function modeTransforms(mode: ControlTypes.Mode): SessionTypes.Transforms
    if mode == "session" then
        return { acquire = acquireTransform, save = saveTransform }
    elseif mode == "unlocked" then
        return { acquire = acquireUnlocked, save = saveUnlocked }
    end
    return exhaustiveMatch(mode)
end

return modeTransforms
