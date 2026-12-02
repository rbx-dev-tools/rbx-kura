-- One line about an answer of Open Cloud the tool did not expect: what was asked, the status and
-- the start of the body, with the API key taken out wherever the body repeats it.
local CloudOrderFormat = require("./CloudOrderFormat")
local CloudTypes = require("../../bench/cloud/CloudTypes")
local redact = require("../../bench/cloud/redact")

local function describeAnswer(what: string, response: CloudTypes.Response, apiKey: string): string
    local body = redact(response.body, { apiKey })
    if #body > CloudOrderFormat.DETAIL_BYTES then
        body = string.sub(body, 1, CloudOrderFormat.DETAIL_BYTES) .. "..."
    end
    return `Open Cloud answered {response.statusCode} to the {what}: {body}`
end

return describeAnswer
