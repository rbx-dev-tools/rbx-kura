-- Two bugs of a game, run on a real Studio server: a change in place of a value the library handed
-- out, and coins spent with a plain update. The development checks Studio forces must catch each
-- one where it is made, with a stack that names the game's own file, and leave the data unchanged.
--
-- It also checks requirement C4 end to end: an instance created with `freezeValues = false`
-- still hands out frozen values in Studio, where the development checks are forced on.
local StudioTypes = require("../StudioTypes")
local grantInPlace = require("../bugs/grantInPlace")
local safeRun = require("../../../src/libraries/safeRun")
local spendByUpdate = require("../bugs/spendByUpdate")
local waitForPlayers = require("../waitForPlayers")

type Caught = { raised: boolean, text: string }

local function catch(run: () -> ()): Caught
    local failure = safeRun(run)
    if failure == nil then
        return { raised = false, text = "" }
    end
    return { raised = true, text = failure.traceback }
end

local function firstLine(text: string): string
    return (string.split(text, "\n"))[1]
end

-- Whether a value handed out by an instance created with `freezeValues = false` is frozen anyway.
local function freezeForced(stage: StudioTypes.Stage): StudioTypes.Fact
    local arrival = stage.game.makeArrival(false)
    local loaded = arrival.loadAsync("c4probe")
    if not loaded.ok then
        return `load refused: {loaded.reason}`
    end
    local value = arrival.read("c4probe", stage.game.coins)
    arrival.releaseAsync(loaded.value)
    return value ~= nil and table.isfrozen(value)
end

local function catchBugs(stage: StudioTypes.Stage): StudioTypes.Verdict
    local ids = waitForPlayers(stage, 1)
    if ids == nil then
        return { ok = false, detail = "the player was not loaded in time", facts = {} }
    end
    local game = stage.game
    local id = ids[1]
    local before = game.playerData.read(id, game.coins)
    local inPlace = catch(function()
        grantInPlace(game, id, 50)
    end)
    local spent = catch(function()
        spendByUpdate(game, id, 50)
    end)
    local after = game.playerData.read(id, game.coins)
    local facts: { [string]: StudioTypes.Fact } = {
        inPlace = firstLine(inPlace.text),
        spent = firstLine(spent.text),
        freezeForcedInStudio = freezeForced(stage),
    }
    if not inPlace.raised or string.find(inPlace.text, "readonly", 1, true) == nil then
        return { ok = false, detail = "the change in place was not caught", facts = facts }
    end
    if string.find(inPlace.text, "grantInPlace", 1, true) == nil then
        return { ok = false, detail = "the stack of the change in place does not name the game's file", facts = facts }
    end
    if not spent.raised or string.find(spent.text, "lowers", 1, true) == nil then
        return { ok = false, detail = "the plain update that spends coins was not caught", facts = facts }
    end
    if string.find(spent.text, "spendByUpdate", 1, true) == nil then
        return { ok = false, detail = "the stack of the spending update does not name the game's file", facts = facts }
    end
    if before == nil or after == nil or after.balance ~= before.balance then
        return { ok = false, detail = "the data changed", facts = facts }
    end
    if facts.freezeForcedInStudio ~= true then
        return { ok = false, detail = "freezeValues = false turned the freeze off in Studio (C4)", facts = facts }
    end
    return {
        ok = true,
        detail = "both bugs raised at the game's own line, data unchanged, freeze forced",
        facts = facts,
    }
end

local scenario: StudioTypes.Scenario = {
    name = "devChecks",
    proves = "The development checks forced in Studio catch a game that changes a value in place or spends with a plain update, with a stack.",
    plan = {
        { kind = "start", clients = 1 },
        { kind = "configure" },
        { kind = "phase", phase = "catch", seconds = 60 },
        { kind = "stop" },
    },
    phases = { catch = catchBugs },
}

return scenario
