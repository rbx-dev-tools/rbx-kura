-- Reads what HttpService:JSONEncode wrote for a buffer: the key of its payload and the payload.
local BufferTypes = require("./BufferTypes")

local function readForm(text: string): BufferTypes.Form
    local key, payload = string.match(text, '^{"m":null,"t":"buffer","(z?base64)":"([A-Za-z0-9+/=]*)"}$')
    return { key = key, payload = payload or "", length = #text }
end

return readForm
