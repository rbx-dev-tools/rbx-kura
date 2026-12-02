-- Runs the serializer of one part of a value and, when it raises, raises again with the part's name in
-- front of the message, so a refused load says which field of which entry is malformed.
--
-- Only the message travels: the stack of a nested part would be appended again at every level of
-- the path. The caller that catches the whole decode (`prepareLoad`, through `safeCall`) takes the
-- stack of this raise, which lies inside the serializer's frames.
local safeCall = require("../../libraries/safeCall")

local function withPath<A, R>(path: string, run: (argument: A) -> R, argument: A): R
    local failure, value = safeCall(run, argument)
    if failure ~= nil then
        error(`{path}: {failure.message}`, 0)
    end
    return value
end

return withPath
