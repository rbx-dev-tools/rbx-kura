-- Takes the first whole message of the language server protocol off what was read from the server:
-- a `Content-Length` header, a blank line, then that many bytes of JSON. Returns the body and
-- what is left, or nil and the input unchanged while the message is not whole yet. Pure.
local function takeMessage(pending: string): (string?, string)
    local headerEnd = string.find(pending, "\r\n\r\n", 1, true)
    if headerEnd == nil then
        return nil, pending
    end
    local length = tonumber(string.match(string.sub(pending, 1, headerEnd - 1), "Content%-Length: *(%d+)"))
    if length == nil then
        error(`a message from the server has no Content-Length: {string.sub(pending, 1, headerEnd - 1)}`, 0)
    end
    local bodyStart = headerEnd + 4
    if #pending < bodyStart + length - 1 then
        return nil, pending
    end
    return string.sub(pending, bodyStart, bodyStart + length - 1), string.sub(pending, bodyStart + length)
end

return takeMessage
