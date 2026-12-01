-- The steps of a slice above its stored version (requirement S2, design 30.3), and a validator per
-- step (S5): the step that produces a wrong shape is named by its version and its label, the steps
-- after it never run, and the record is untouched.
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareSlice = require("./declareSlice")
local prepareLoad = require("./prepareLoad")
local runSteps = require("./runSteps")
local sealDeclarations = require("./sealDeclarations")

local function hasNumber(field: string): (value: unknown) -> boolean
    return function(value: unknown): boolean
        local fields = asTable(value)
        return fields ~= nil and type(fields[field]) == "number"
    end
end

-- Coins went from a number to `{ balance }`, then gained `gems`, then `spent`. The second step
-- is broken when asked: it writes the balance as text.
local function registry(broken: boolean, validated: boolean, ran: { string }): SliceTypes.Registry
    local secondValidate: ((value: unknown) -> boolean)? = if validated then hasNumber("balance") else nil
    local checksBalance: ((value: unknown) -> boolean)? = hasNumber("balance")
    local checksSpent: ((value: unknown) -> boolean)? = hasNumber("spent")
    local slices: SliceTypes.Registry = { slices = {}, order = {} }
    declareSlice(slices, {
        key = "coins",
        default = { balance = 0, gems = 0, spent = 0 },
        migrations = {
            {
                label = "toTable",
                up = function(old: unknown): unknown
                    table.insert(ran, "to-table")
                    return { balance = old }
                end,
                validate = checksBalance,
            },
            {
                label = "addGems",
                up = function(old: unknown): unknown
                    table.insert(ran, "add-gems")
                    local fields: { [unknown]: unknown } = asTable(old) or {}
                    local balance = fields.balance
                    return { balance = if broken then tostring(balance) else balance, gems = 0 }
                end,
                validate = secondValidate,
            },
            {
                label = "addSpent",
                up = function(old: unknown): unknown
                    table.insert(ran, "add-spent")
                    local fields: { [unknown]: unknown } = asTable(old) or {}
                    return { balance = fields.balance, gems = fields.gems, spent = 0 }
                end,
                validate = checksSpent,
            },
        },
    })
    return slices
end

-- Runs the steps of one slice from a stored version, as a load does: the value at the end, how
-- many steps ran, and why the walk stopped.
local function walkOne(
    slices: SliceTypes.Registry,
    key: string,
    value: unknown,
    from: number
): (unknown, number, string?)
    sealDeclarations(slices, "the spec")
    local seal = slices.seal
    assert(seal ~= nil, "sealed")
    local walk: SliceTypes.Walk =
        { values = { [key] = value }, positions = { [key] = from }, held = { [key] = true }, ran = {} }
    local problem = runSteps(slices, seal, walk, true)
    return walk.values[key], walk.ran[key] or 0, problem
end

local function recordWith(data: { [string]: unknown }): RecordTypes.Record
    return { format = 2, data = data, meta = { owner = { epoch = 1, renewCount = 0 } }, zones = {} }
end

return function(spec: SpecTypes.Spec)
    spec.test("a chain whose steps all pass their validators runs to the end", function(expect)
        local ran: { string } = {}
        local value, count, problem = walkOne(registry(false, true, ran), "coins", 12, 0)
        expect.equal(problem, nil)
        expect.equal(value, { balance = 12, gems = 0, spent = 0 })
        expect.equal(count, 3)
    end)

    spec.test("a value stored at a version runs only the steps above it", function(expect)
        local ran: { string } = {}
        local value, count = walkOne(registry(false, true, ran), "coins", { balance = 4 }, 1)
        expect.equal(ran, { "add-gems", "add-spent" })
        expect.equal(count, 2)
        expect.equal(value, { balance = 4, gems = 0, spent = 0 })
        local _, none = walkOne(registry(false, true, ran), "coins", { balance = 4, gems = 0, spent = 0 }, 3)
        expect.equal(none, 0, "a value at the last version runs nothing")
    end)

    spec.test("the second of three steps produces a wrong shape: refused at that step", function(expect)
        local ran: { string } = {}
        local stored = recordWith({ coins = 12 })
        local prepared = prepareLoad(registry(true, true, ran), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "MigrationFailed")
        local detail = prepared.detail or ""
        expect.truthy(string.find(detail, 'slice "coins" step 2 ("addGems") produced', 1, true) ~= nil, detail)
        expect.equal(ran, { "to-table", "add-gems" }, "the third step never ran")
        expect.equal(stored.data.coins, 12, "the record is untouched")
        expect.equal(stored.meta.versions, nil)
    end)

    spec.test("a step with no validator is checked by the next one that has one", function(expect)
        local ran: { string } = {}
        local _, count, problem = walkOne(registry(true, false, ran), "coins", 12, 0)
        expect.equal(ran, { "to-table", "add-gems", "add-spent" })
        expect.equal(count, 3)
        -- The third step copies the text balance and adds `spent`, which its own validator checks:
        -- the broken balance passes it, so the slice's validator is the one that refuses, at load.
        expect.equal(problem, nil)
        local prepared = prepareLoad(registry(true, false, {}), recordWith({ coins = 12 }), false)
        expect.equal(prepared.reason, "MigrationFailed")
        expect.truthy(string.find(prepared.detail or "", 'slice "coins" step 3 ("addSpent")', 1, true) ~= nil)
    end)

    spec.test("a validator that refuses names the unchecked steps before it", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "level",
            default = 1,
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return if type(old) == "number" then old * 2 else old
                    end,
                },
                {
                    up = function(old: unknown): unknown
                        return tostring(old)
                    end,
                },
                {
                    label = "check",
                    up = function(old: unknown): unknown
                        return old
                    end,
                    validate = function(value: unknown): boolean
                        return type(value) == "number"
                    end,
                },
            },
        })
        local _, _, problem = walkOne(slices, "level", 3, 0)
        local detail = problem or ""
        expect.truthy(string.find(detail, 'slice "level" step 3 ("check")', 1, true) ~= nil, detail)
        expect.truthy(string.find(detail, "no validator: step 1, step 2", 1, true) ~= nil, detail)
    end)

    spec.test("a validator that raises refuses the step with its error", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "level",
            default = 1,
            migrations = {
                {
                    up = function(old: unknown): unknown
                        return old
                    end,
                    validate = function(): boolean
                        error("the validator broke")
                    end,
                },
            },
        })
        local _, _, problem = walkOne(slices, "level", 3, 0)
        expect.truthy(string.find(problem or "", "the validator broke", 1, true) ~= nil)
    end)
end
