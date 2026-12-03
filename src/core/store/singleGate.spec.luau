-- The one gate of a slice's value (requirements A3, A14, E7, guard of the 1.0 promise): every path
-- of the game or of a plug-in that changes a slice runs the same checks before the value is kept,
-- the `allow` hooks, the validator, the stored form and its size (`checkSlice`), the size of the
-- whole record (`recordRefusal`), and what the valuables lost, an update refused or reported where
-- an operation may lower. The paths: `update`, `apply`, `applyAll` (an operation step and an update
-- step), a slice's `beforeSave` collector, an update made in `store.beforeSave`, and `host.apply`
-- of a plug-in. A reset, a restore and a migration replace the value without asking the game: an
-- admin's act, or a load that validates what it reads, never a change of the game.
--
-- Behavioural: each path tries each refused value and must keep none. Structural: every function
-- of `src` and `modules` that writes a slice's value is one of the known writers, so a new path
-- cannot skip the gate unseen.
local KuraTypes = require("../../KuraTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("./createStore")
local fs = require("@lune/fs")
local hostOf = require("./hostOf")

type Coins = { balance: number, note: string? }
type Path =
    "update"
    | "apply"
    | "applyAll operation"
    | "applyAll update"
    | "slice beforeSave"
    | "store beforeSave"
    | "host apply"

local USER = 1234567890
local PATHS: { Path } = {
    "update",
    "apply",
    "applyAll operation",
    "applyAll update",
    "slice beforeSave",
    "store beforeSave",
    "host apply",
}
-- The paths a plain update takes: the ones where a lowered amount is refused (A3).
local UPDATES: { Path } = { "update", "applyAll update", "slice beforeSave", "store beforeSave" }

-- Accepts a table with a finite or infinite number under `balance` below 1000: the shape check,
-- not the validator, must refuse a NaN or an infinity.
local function validCoins(value: unknown): boolean
    local fields = asTable(value)
    return fields ~= nil and type(fields.balance) == "number" and not (fields.balance >= 1000)
end

-- Tries to put `value` in the coins of one record through `path`, on a new world; `setup` gets
-- the store and its slice first. Answers the balance the game reads after, and whether the try
-- raised.
local function tryPath(
    path: Path,
    value: Coins,
    setup: ((store: KuraTypes.Store, coins: KuraTypes.Slice<Coins>) -> ())?
): (unknown, boolean)
    local world = createMemoryWorld()
    local store = createStore({ services = world.server("job-a"), storeName = "spec" })
    local coins = store.slice<<Coins>>({
        key = "coins",
        default = { balance = 7 },
        validate = validCoins,
        maxBytes = 120,
        valuables = {
            coins = function(data: Coins): number
                return data.balance
            end,
        },
    })
    local set = coins.operation({
        name = "Gate.set",
        run = function(_: Coins, new: Coins): (Coins?, nil)
            return new, nil
        end,
    })
    local pending: Coins? = nil
    coins.beforeSave(function(_: KuraTypes.Id, _: Coins): Coins?
        return if path == "slice beforeSave" then pending else nil
    end)
    store.beforeSave(function(id: KuraTypes.Id)
        local given = pending
        if path == "store beforeSave" and given ~= nil then
            pending = nil
            coins.update(id, function(_: Coins): Coins?
                return given
            end)
        end
    end)
    local loaded = store.loadAsync(USER)
    assert(loaded.ok, "the record loads")
    if setup ~= nil then
        setup(store, coins)
    end
    local ok = pcall(function()
        if path == "update" then
            coins.update(USER, function(_: Coins): Coins?
                return value
            end)
        elseif path == "apply" then
            store.apply(USER, set, value)
        elseif path == "applyAll operation" then
            store.applyAll({ store.step(USER, set, value) })
        elseif path == "applyAll update" then
            store.applyAll({
                {
                    kind = "update",
                    id = USER,
                    slice = "coins",
                    edit = function(_: unknown): unknown
                        return value
                    end,
                },
            })
        elseif path == "host apply" then
            hostOf(store).apply(loaded.value, "Gate.set", value, nil, "game")
        else
            pending = value
            store.saveAsync(USER)
        end
    end)
    local read = store.read(USER, coins)
    local balance = if read ~= nil then read.balance else nil
    store.releaseAsync(loaded.value)
    return balance, not ok
end

-- The functions that write a slice's value in a session, by file: each is a known writer whose
-- spec proves it runs the gate, or a declared exception.
local WRITERS: { [string]: string } = {
    ["src/core/store/keepSlice.luau"] = "the one place a value is kept: callers below",
    ["src/core/store/commitSlice.luau"] = "update, after the gate",
    ["src/core/store/update.luau"] = "the gate: askAllow, runEdit (checkSlice, findLowered), recordRefusal",
    ["src/core/store/applySteps.luau"] = "the gate: askAllow, runStep (checkSlice), recordRefusal, findEditLowered",
    ["src/core/session/collectSlices.luau"] = "the gate: checkSlice, findLowered, checkCollected",
    ["src/core/store/replaceSlices.luau"] = "exception: a reset or a restore, an admin's act",
}

local function luauFiles(folder: string, into: { string })
    for _, name in fs.readDir(folder) do
        local path = `{folder}/{name}`
        if fs.isDir(path) then
            luauFiles(path, into)
        elseif string.sub(name, -5) == ".luau" and not string.find(name, "%.spec%.luau$") then
            table.insert(into, path)
        end
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("a value the gate accepts is kept on every path", function(expect)
        for _, path: Path in PATHS do
            expect.equal(tryPath(path, { balance = 20 }), 20, path)
        end
    end)

    spec.test("an allow hook that refuses the slice keeps every path out", function(expect)
        for _, path: Path in PATHS do
            local balance = tryPath(path, { balance = 20 }, function(_, coins)
                coins.allow(function(_: KuraTypes.Request): KuraTypes.AllowReason?
                    return "Closed"
                end)
            end)
            expect.equal(balance, 7, path)
        end
    end)

    spec.test("the validator, the stored form and the size refuse on every path", function(expect)
        local refused: { [string]: Coins } = {
            validator = { balance = 5000 },
            nan = { balance = 0 / 0 },
            infinity = { balance = -math.huge },
            size = { balance = 1, note = string.rep("x", 200) },
        }
        for name, value in refused do
            for _, path: Path in PATHS do
                expect.equal(tryPath(path, value), 7, `{name} through {path}`)
            end
        end
    end)

    spec.test("a lowered amount is refused on the update paths and moves through operations", function(expect)
        for _, path: Path in PATHS do
            local expected = if table.find(UPDATES, path) ~= nil then 7 else 3
            expect.equal(tryPath(path, { balance = 3 }), expected, path)
        end
    end)

    spec.test("a reset is the declared exception: an admin's act the allow hooks are not asked about", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("job-a"), storeName = "spec" })
        local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 7 }, validate = validCoins })
        local loaded = store.loadAsync(USER)
        assert(loaded.ok, "the record loads")
        coins.update(USER, function(_: Coins): Coins?
            return { balance = 20 }
        end)
        coins.allow(function(_: KuraTypes.Request): KuraTypes.AllowReason?
            return "Closed"
        end)
        expect.truthy(store.resetAsync(USER).ok, "the reset is not asked")
        local read = store.read(USER, coins)
        expect.equal(if read ~= nil then read.balance else nil, 7)
        store.releaseAsync(loaded.value)
    end)

    spec.test("every function that writes a slice's value is a known writer", function(expect)
        local files: { string } = {}
        luauFiles("src", files)
        luauFiles("modules", files)
        local found: { [string]: boolean } = {}
        for _, path in files do
            for line in string.gmatch(fs.readFile(path), "[^\n]+") do
                local code = string.gsub(line, "%-%-.*$", "")
                if
                    string.find(code, "keepSlice%(")
                    or string.find(code, "commitSlice%(")
                    or string.find(code, "%.data%[[%w_.]+%]%s*=[^=]")
                then
                    found[path] = true
                end
            end
        end
        for path in found do
            expect.truthy(WRITERS[path] ~= nil, `{path} writes a slice's value: add it to the gate spec`)
        end
        for path in WRITERS do
            expect.truthy(found[path], `{path} no longer writes a slice: remove it from the list`)
        end
        local update = fs.readFile("src/core/store/update.luau")
        local steps = fs.readFile("src/core/store/applySteps.luau")
        local collect = fs.readFile("src/core/session/collectSlices.luau")
            .. fs.readFile("src/core/session/checkCollected.luau")
        for _, call in { "askAllow", "runEdit", "recordRefusal", "reportLowered" } do
            expect.truthy(string.find(update, call, 1, true), `update calls {call}`)
        end
        for _, call in { "askAllow", "runStep", "recordRefusal", "findEditLowered", "reportLowered" } do
            expect.truthy(string.find(steps, call, 1, true), `applySteps calls {call}`)
        end
        for _, call in { "checkSlice", "findLowered", "askAllow", "recordRefusal", "reportLowered" } do
            expect.truthy(string.find(collect, `{call}(`, 1, true), `collectSlices calls {call}`)
        end
        expect.truthy(
            string.find(fs.readFile("src/core/store/runEdit.luau"), "checkSlice(", 1, true) ~= nil,
            "runEdit calls checkSlice"
        )
        expect.truthy(
            string.find(fs.readFile("src/core/store/runStep.luau"), "checkSlice(", 1, true) ~= nil,
            "runStep calls checkSlice"
        )
    end)
end
