-- The small and medium slices of the study: earn coins (one number), and progress one quest of
-- fifty, written in each style. One file for all styles, on purpose: the study compares them side
-- by side.
local ImmutTypes = require("../ImmutTypes")

type Coins = ImmutTypes.Coins
type Quests = ImmutTypes.Quests
type Targets = ImmutTypes.Targets

local QUEST = "quest-7"

local smallOps = {
    earnManual = function(data: Coins, _targets: Targets): Coins
        return { balance = data.balance + 25 }
    end,
    earnMutable = function(data: Coins, _targets: Targets)
        data.balance += 25
    end,

    progressManual = function(data: Quests, _targets: Targets): Quests
        local quest = table.clone(data[QUEST])
        quest.progress += 1
        quest.done = quest.progress >= quest.goal
        local new = table.clone(data)
        new[QUEST] = quest
        return new
    end,
    progressMutable = function(data: Quests, _targets: Targets)
        local quest = data[QUEST]
        quest.progress += 1
        quest.done = quest.progress >= quest.goal
    end,
}

return smallOps
