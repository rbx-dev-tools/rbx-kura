-- Whether the error of a data store call says Studio has no access to the data stores
-- (requirement A18): the cause to announce, or nil for any other error. Pure.
local StorageFormat = require("./StorageFormat")

local function noAccessCause(message: string): string?
    for _, pattern in StorageFormat.NO_ACCESS do
        if string.find(message, pattern.text, 1, true) ~= nil then
            return pattern.cause
        end
    end
    return nil
end

return noAccessCause
