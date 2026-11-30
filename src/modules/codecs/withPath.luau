-- Runs the codec of one part of a value and, when it raises, raises again with the part's name in
-- front of the message, so a refused load says which field of which entry is malformed.
local function withPath<A, R>(path: string, run: (argument: A) -> R, argument: A): R
    local ok, result = pcall(run, argument)
    if not ok then
        error(`{path}: {tostring(result)}`, 0)
    end
    return result
end

return withPath
