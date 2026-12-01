-- The exit code of a spec run (`SpecFormat.EXIT`): a file that did not finish outranks a failed
-- test, since the tests it never ran may have failed too; an empty run is refused, so a filter
-- that matches nothing never passes for a green run.
local SpecFormat = require("./SpecFormat")
local SpecTypes = require("./SpecTypes")

local function specExitCode(summary: SpecTypes.Summary): number
    if #summary.unfinished > 0 or summary.passed + summary.failed < summary.started then
        return SpecFormat.EXIT.unfinished
    elseif summary.failed > 0 then
        return SpecFormat.EXIT.failed
    elseif summary.files == 0 then
        return SpecFormat.EXIT.refused
    end
    return SpecFormat.EXIT.passed
end

return specExitCode
