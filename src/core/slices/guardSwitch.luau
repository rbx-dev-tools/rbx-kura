-- The game's `rolloutSwitch` as the slices ask it (requirement S3, design 30.5): a function that
-- raises, yields or answers no boolean counts as unreadable (nil), so a save keeps the pair of
-- versions it would have written (`writePair`), and the defect is warned.
local callGame = require("../../libraries/callGame")

type Switch = (name: string) -> boolean?

local function guardSwitch(switch: Switch?, detectYields: boolean, warn: (message: string) -> ()): Switch?
    if switch == nil then
        return nil
    end
    return function(name: string): boolean?
        local failure, on = callGame(detectYields, switch, name)
        if failure ~= nil then
            warn(`rolloutSwitch failed for "{name}": {failure.traceback}`)
            return nil
        end
        return if type(on) == "boolean" then on else nil
    end
end

return guardSwitch
