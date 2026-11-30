-- The largest length whose measure is at most `target`, and the next length, with their measures.
-- From `guess`, a few proportional steps (the measure of a buffer is close to proportional to its
-- length), then growth by half while nothing passes the target, then the gap halved. Assumes the
-- measure grows with the length. The second length is nil when `most` still fits.
local PROPORTIONAL_STEPS = 4

local function findLength(
    measure: (length: number) -> number,
    target: number,
    guess: number,
    most: number
): (number, number, number?, number?)
    local known: { [number]: number } = {}
    local function at(length: number): number
        local value = known[length] or measure(length)
        known[length] = value
        return value
    end
    local low = 0
    -- The smallest length known to pass the target; -1 while there is none.
    local high = -1
    local length = math.clamp(guess, 1, most)
    for _ = 1, PROPORTIONAL_STEPS do
        local value = at(length)
        if value <= target then
            low = math.max(low, length)
        else
            high = if high < 0 then length else math.min(high, length)
        end
        local nextLength = math.clamp(length * target // math.max(value, 1), 1, most)
        if nextLength == length then
            break
        end
        length = nextLength
    end
    length = math.max(low, 1)
    while high < 0 do
        if at(length) > target then
            high = length
        elseif length >= most then
            return length, at(length), nil, nil
        else
            low = length
            length = math.min(most, math.ceil(length * 1.5))
        end
    end
    while high - low > 1 do
        local middle = (low + high) // 2
        if at(middle) <= target then
            low = middle
        else
            high = middle
        end
    end
    return low, at(low), high, at(high)
end

return findLength
