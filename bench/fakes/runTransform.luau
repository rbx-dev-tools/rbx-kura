-- Runs one UpdateAsync transform in a thread of its own, so a yield is seen instead of suspending
-- the call. Returns the new value, the user ids and the metadata the transform returned, or nil
-- when it threw, yielded or returned nil: each cancels the write without an error and is not run
-- again, as measured on the real service (Q4 of docs/bench.md).
local DataStoreTypes = require("./DataStoreTypes")

local function runTransform(
    transform: DataStoreTypes.Transform,
    value: unknown,
    info: DataStoreTypes.KeyInfo?
): (unknown, { number }?, { [string]: unknown }?)
    local thread = coroutine.create(transform)
    local ok, result, userIds, metadata = coroutine.resume(thread, value, info)
    if not ok or coroutine.status(thread) ~= "dead" then
        return nil, nil, nil
    end
    return result, userIds, metadata
end

return runTransform
