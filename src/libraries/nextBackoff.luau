-- The delay before retry number `attempt` (1 for the first): the entry of `steps` at that
-- position, or `last` once the steps are used up, spread by `jitter` around its value. `draw` is a
-- number in [0, 1), so the same draw gives the same delay.
local function nextBackoff(steps: { number }, last: number, attempt: number, jitter: number, draw: number): number
    local base = steps[math.max(attempt, 1)] or last
    return base * (1 - jitter + 2 * jitter * draw)
end

return nextBackoff
