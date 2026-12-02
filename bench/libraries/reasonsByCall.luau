-- The table of the reasons page that says, for each reason, which calls of the core answer it
-- (requirement A13): written from `ReasonFormat`, so the page and the lists cannot differ
-- (`reasonsPerCall.spec`). Reasons in the order of the union `Reason`; a reason no call of the
-- core answers (a module's own) has no row.
local ReasonFormat = require("../../src/core/store/ReasonFormat")
local readReasonTypes = require("./readReasonTypes")

local function reasonsByCall(): string
    local lines = { "| Reason | Answered by |", "|---|---|" }
    local reasons: { string } = readReasonTypes().Reason or {}
    for _, reason in reasons do
        local calls: { string } = {}
        for _, call in ReasonFormat.CALLS do
            if table.find(call.reasons, reason) ~= nil then
                for _, name in call.calls do
                    -- A call in code, a kind of hook in words.
                    table.insert(calls, if string.find(name, " ", 1, true) then name else `\`{name}\``)
                end
            end
        end
        if #calls > 0 then
            table.insert(lines, `| \`{reason}\` | {table.concat(calls, ", ")} |`)
        end
    end
    return table.concat(lines, "\n")
end

return reasonsByCall
