-- A deterministic set of `count` quests, the medium slice of the study.
local ImmutTypes = require("../ImmutTypes")
local createPrng = require("../../sim/createPrng")

local function makeQuests(seed: number, count: number): ImmutTypes.Quests
    local prng = createPrng(seed, 1)
    local quests: ImmutTypes.Quests = {}
    for index = 1, count do
        local goal = prng.integer(5, 100)
        quests[`quest-{index}`] = {
            progress = prng.integer(0, goal - 1),
            goal = goal,
            done = false,
            claimed = false,
            rewards = { coins = prng.integer(10, 500), gems = prng.integer(0, 5) },
        }
    end
    return quests
end

return makeQuests
