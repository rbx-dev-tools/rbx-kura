-- The replay token of a tape: `v1:<seed>:<draw>,<draw>,...`, each draw the 32-bit integer in
-- hexadecimal, the trailing zeros dropped (a replay draws 0 past the end). The token is the whole
-- case: `lune run bench -- replay <scenario> --tape <token>` runs it again.
local ExploreFormat = require("./ExploreFormat")
local ExploreTypes = require("./ExploreTypes")
local trimTape = require("./trimTape")

local function encodeTape(token: ExploreTypes.Token): string
    local draws: { string } = {}
    for _, draw in trimTape(token.tape) do
        table.insert(draws, string.format("%x", draw))
    end
    return `{ExploreFormat.TOKEN_VERSION}:{string.format("%d", token.seed)}:{table.concat(draws, ",")}`
end

return encodeTape
