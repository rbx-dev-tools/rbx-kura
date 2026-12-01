-- The depth rule at every edit, on a live server (requirement E7, design 19.4): a value nested
-- deeper than `SliceFormat.MAX_DEPTH` is refused when it is written, by the public API and with
-- the development checks off, because the save refuses it and would then fail for the whole
-- record, release included.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createPlayerData = require("../store/createPlayerData")

local USER_ID = 1234567890

type Tree = { [string]: unknown }

-- `levels` tables, one inside the other, around `core`.
local function nest(core: unknown, levels: number): Tree
    local tree: Tree = { leaf = core }
    for _ = 2, levels do
        tree = { child = tree }
    end
    return tree
end

-- A game on a live server: nothing forces `validateEveryWrite` there.
local function createGame(): (PlayerDataTypes.PlayerData, PlayerDataTypes.Slice<Tree>)
    local services = createMemoryWorld().server("job-a")
    services.server.testWorld = nil
    local playerData = createPlayerData(services, { game = "spec", dataVersion = 1, environment = "test" })
    local empty: Tree = {}
    local slice = playerData.slice({
        key = "tree",
        default = empty,
        validate = function(value: unknown): boolean
            return type(value) == "table"
        end,
    })
    assert(playerData.loadAsync(USER_ID).ok, "the record loads")
    return playerData, slice
end

return function(spec: SpecTypes.Spec)
    spec.test("an edit that nests a value too deep is refused, and the record still saves", function(expect)
        local playerData, slice = createGame()
        local fits = playerData.update(USER_ID, slice, function(): Tree
            return nest(1, SliceFormat.MAX_DEPTH)
        end)
        expect.truthy(fits.ok, "the deepest value a slice may hold is accepted")
        local deep = playerData.update(USER_ID, slice, function(): Tree
            return nest(1, SliceFormat.MAX_DEPTH + 1)
        end)
        expect.equal(deep.ok, false)
        if not deep.ok then
            expect.equal(deep.reason, "Invalid")
            expect.truthy(string.find(tostring(deep.detail), "nested deeper", 1, true) ~= nil, tostring(deep.detail))
        end
        expect.equal(playerData.saveAsync(USER_ID), "Saved", "the save of the record is not broken")
    end)

    spec.test("a value already checked counts for the depth when an edit puts it under new tables", function(expect)
        local playerData, slice = createGame()
        local half = SliceFormat.MAX_DEPTH / 2
        expect.truthy(playerData.update(USER_ID, slice, function(): Tree
            return nest(1, half + 10)
        end).ok)
        -- The old value is frozen and known: the walk skips it, and still counts its depth.
        local wrapped = playerData.update(USER_ID, slice, function(old: Tree): Tree
            return nest(old, half)
        end)
        expect.equal(wrapped.ok, false, "new tables around a known one, too deep together")
        local fits = playerData.update(USER_ID, slice, function(old: Tree): Tree
            return nest(old, half - 10)
        end)
        expect.truthy(fits.ok, "the same at the limit is accepted")
        expect.equal(playerData.saveAsync(USER_ID), "Saved")
    end)
end
