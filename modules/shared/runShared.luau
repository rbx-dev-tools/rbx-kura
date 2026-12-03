-- Runs one operation of a shared kind on a copy of the value, inside the transform (design 34.4,
-- step 3): the new value, or why it was refused. The checks are those of a slice with no serializer: a
-- `run` that raises or yields (A12), returns nil (`Refused`, its second result the detail), or
-- returns a value a data store refuses, that does not have the shape of the default (`Invalid`),
-- or that passes `maxBytes` (`TooLarge`). A refusal changes nothing: the copy is dropped.
local Kura = require("./roblox_packages/Kura")
local SharedTypes = require("./SharedTypes")
local callGame = Kura.internal.callGame
local deepCopy = Kura.internal.deepCopy
local isStorable = Kura.internal.isStorable

local function runShared(
    rules: SharedTypes.Rules,
    data: unknown,
    operation: string,
    args: unknown
): (unknown, SharedTypes.Refusal?)
    local run = rules.run[operation]
    if run == nil then
        return nil, { reason = "UnknownOperation", detail = operation }
    end
    local failure, value, detail = callGame(true, run, deepCopy(data), deepCopy(args))
    if failure ~= nil then
        return nil, { reason = if failure.kind == "Yielded" then "Yielded" else "Raised", detail = failure.message }
    elseif value == nil then
        local storable = isStorable(detail, { refuseBuffers = true })
        return nil, { reason = "Refused", detail = if storable then detail else tostring(detail) }
    end
    local storable, problem = isStorable(value, { refuseBuffers = true })
    if not storable then
        return nil, { reason = "Invalid", detail = problem }
    elseif not rules.validate(value) then
        return nil, { reason = "Invalid", detail = "the value does not have the shape of the default" }
    elseif rules.measure(value) > rules.maxBytes then
        return nil, { reason = "TooLarge", detail = rules.maxBytes }
    end
    return value, nil
end

return runShared
