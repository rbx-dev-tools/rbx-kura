-- `text` with every occurrence of a secret replaced. Everything the runner prints or writes goes
-- through it: an answer of Open Cloud can repeat the universe or the place it was asked about.
local CloudFormat = require("./CloudFormat")

local function redact(text: string, secrets: { string }): string
    local cleaned = text
    for _, secret in secrets do
        if secret ~= "" then
            local parts = string.split(cleaned, secret)
            cleaned = table.concat(parts, CloudFormat.REDACTED)
        end
    end
    return cleaned
end

return redact
