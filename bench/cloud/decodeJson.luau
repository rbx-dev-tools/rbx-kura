-- The fields of a JSON object, or nil when the text is not one. Answers of Open Cloud enter the
-- runner through here, as a table of unknown values to narrow.
local asTable = require("../../src/libraries/asTable")
local serde = require("@lune/serde")

local function decodeJson(body: string): { [unknown]: unknown }?
    local ok, decoded = pcall(serde.decode, "json" :: "json", body)
    return if ok then asTable(decoded) else nil
end

return decodeJson
