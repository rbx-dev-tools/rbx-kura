-- Gives a slice value back the type it was declared with. A host hands every slice as `unknown`,
-- because one registry holds the slices of every feature; the game that declared the slice knows
-- its shape. `sample` only carries the type. This is the one cast of the test game.
local function shaped<T>(_: T, data: unknown): T
    return data :: any
end

return shaped
