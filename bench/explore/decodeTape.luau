-- Reads a replay token (`encodeTape`). Nil when it is not one: another version, a seed that is not
-- an integer, a draw that is not hexadecimal or does not fit in 32 bits.
local ExploreFormat = require("./ExploreFormat")
local ExploreTypes = require("./ExploreTypes")
local SimFormat = require("../sim/SimFormat")
local SimTypes = require("../sim/SimTypes")

local function decodeTape(token: string): ExploreTypes.Token?
    local version, seedText, drawsText = string.match(token, "^([^:]+):(%-?%d+):([%x,]*)$")
    if version ~= ExploreFormat.TOKEN_VERSION or seedText == nil or drawsText == nil then
        return nil
    end
    local seed = tonumber(seedText)
    if seed == nil then
        return nil
    end
    local tape: SimTypes.Tape = {}
    if drawsText ~= "" then
        for _, text in string.split(drawsText, ",") do
            local draw = if #text >= 1 and #text <= 8 then tonumber(text, 16) else nil
            if draw == nil or draw >= SimFormat.UNIT_RANGE then
                return nil
            end
            table.insert(tape, draw)
        end
    end
    return { seed = seed, tape = tape }
end

return decodeTape
