-- Polls `check` every `poll` seconds until it holds or `seconds` have passed on the local clock.
-- Returns whether it held. `check` must not yield.
local function waitUntil(
    wait: (seconds: number) -> number,
    clock: () -> number,
    seconds: number,
    poll: number,
    check: () -> boolean
): boolean
    local deadline = clock() + seconds
    while not check() do
        if clock() >= deadline then
            return false
        end
        wait(poll)
    end
    return true
end

return waitUntil
