-- The place part of a store name `buildName` made ("p<place>"), or nil when the name has none.
-- The parts are game, kind, environment and version, then the place when there is one: a part
-- that only looks like one further on (a test run) is no place.
local NamingFormat = require("./NamingFormat")

local function placeOfStore(store: string): string?
    local part = string.split(store, NamingFormat.SEPARATOR)[5]
    if part ~= nil and string.match(part, "^" .. NamingFormat.PLACE_PREFIX .. "%d+$") ~= nil then
        return part
    end
    return nil
end

return placeOfStore
