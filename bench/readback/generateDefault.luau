-- A random default of a slice for the read-back property (`runReadBack`): a table of named fields,
-- each a number, a string, a boolean, a nested table of fields, a dictionary of items (empty, or
-- holding items a player owns: the case a deep fill gave back after a sale), or an array.
local ReadBackFormat = require("./ReadBackFormat")
local SimTypes = require("../sim/SimTypes")

local function generateDefault(prng: SimTypes.Prng, depth: number): { [string]: unknown }
    local default: { [string]: unknown } = {}
    for index = 1, prng.integer(1, ReadBackFormat.MAX_FIELDS) do
        local name = `f{index}`
        local kind = prng.integer(1, if depth < ReadBackFormat.MAX_DEPTH then 7 else 4)
        if kind == 1 then
            default[name] = prng.integer(0, 9)
        elseif kind == 2 then
            default[name] = `s{prng.integer(0, 9)}`
        elseif kind == 3 then
            default[name] = prng.chance(0.5)
        elseif kind == 4 then
            default[name] = if prng.chance(0.5) then {} else { 1, 2, 3 }
        elseif kind == 5 then
            default[name] = generateDefault(prng, depth + 1)
        elseif kind == 6 then
            -- Items a new player owns, by id: what a sale must remove for good.
            default[name] = if prng.chance(0.3) then {} else { starter = true, badge = true }
        else
            default[name] = if prng.chance(0.3) then {} else { gold = 1, gems = 2 }
        end
    end
    return default
end

return generateDefault
