-- The text of the API snapshot from its lines (`buildApi`): the stable section, then the internal
-- one (`isInternal`), each in the order given. Pure.
local ApiFormat = require("./ApiFormat")
local isInternal = require("./isInternal")

local function renderApi(lines: { string }): string
    local stable: { string } = { ApiFormat.STABLE_HEADER }
    local internal: { string } = { ApiFormat.INTERNAL_HEADER }
    for _, line in lines do
        table.insert(if isInternal(line) then internal else stable, line)
    end
    return `{table.concat(stable, "\n")}\n{table.concat(internal, "\n")}\n`
end

return renderApi
