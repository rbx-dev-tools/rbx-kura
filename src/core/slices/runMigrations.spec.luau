-- A validator per migration step (requirement S5, design 24.1): the step that produces a wrong
-- shape is named, the steps after it never run, and the record is untouched.
local RecordTypes = require("../record/RecordTypes")
local SliceTypes = require("./SliceTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local asTable = require("../../libraries/asTable")
local declareSlice = require("./declareSlice")
local prepareLoad = require("./prepareLoad")
local runMigrations = require("./runMigrations")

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
                name = "to-table",
                up = function(old: unknown): unknown
                    table.insert(ran, "to-table")
                    return { balance = old }
                end,
                validate = checksBalance,
            },
            {
                name = "add-gems",
                up = function(old: unknown): unknown
                    table.insert(ran, "add-gems")
                    local fields: { [unknown]: unknown } = asTable(old) or {}
                    local balance = fields.balance
                    return { balance = if broken then tostring(balance) else balance, gems = 0 }
                end,
                validate = secondValidate,
            },
            {
                name = "add-spent",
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

local function recordWith(data: { [string]: unknown }): RecordTypes.Record
    return { format = 1, data = data, meta = { owner = { epoch = 1, renewCount = 0 }, migrations = {} }, zones = {} }
end

return function(spec: SpecTypes.Spec)
    spec.test("a chain whose steps all pass their validators runs to the end", function(expect)
        local ran: { string } = {}
        local value, names, problem = runMigrations(registry(false, true, ran).slices.coins, 12, {}, true)
        expect.equal(problem, nil)
        expect.equal(value, { balance = 12, gems = 0, spent = 0 })
        expect.equal(names, { "coins/to-table", "coins/add-gems", "coins/add-spent" })
    end)

    spec.test("the second of three steps produces a wrong shape: refused at that step", function(expect)
        local ran: { string } = {}
        local stored = recordWith({ coins = 12 })
        local prepared = prepareLoad(registry(true, true, ran), stored, false)
        expect.equal(prepared.ok, false)
        expect.equal(prepared.reason, "MigrationFailed")
        local detail = prepared.detail or ""
        expect.truthy(string.find(detail, 'slice "coins", step "add-gems"', 1, true) ~= nil, detail)
        expect.equal(ran, { "to-table", "add-gems" }, "the third step never ran")
        expect.equal(stored.data.coins, 12, "the record is untouched")
        expect.equal(stored.meta.migrations, {})
    end)

    spec.test("a step with no validator is checked by the next one that has one", function(expect)
        local ran: { string } = {}
        local _, names, problem = runMigrations(registry(true, false, ran).slices.coins, 12, {}, true)
        expect.equal(ran, { "to-table", "add-gems", "add-spent" })
        expect.equal(names, { "coins/to-table", "coins/add-gems", "coins/add-spent" })
        -- The third step copies the text balance and adds `spent`, which its own validator checks:
        -- the broken balance passes it, so the slice's validator is the one that refuses, at load.
        expect.equal(problem, nil)
        local prepared = prepareLoad(registry(true, false, {}), recordWith({ coins = 12 }), false)
        expect.equal(prepared.reason, "MigrationFailed")
        expect.truthy(string.find(prepared.detail or "", 'migration "coins/add-spent"', 1, true) ~= nil)
    end)

    spec.test("a validator that refuses names the unchecked steps before it", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "level",
            default = 1,
            migrations = {
                {
                    name = "double",
                    up = function(old: unknown): unknown
                        return if type(old) == "number" then old * 2 else old
                    end,
                },
                {
                    name = "as-text",
                    up = function(old: unknown): unknown
                        return tostring(old)
                    end,
                },
                {
                    name = "check",
                    up = function(old: unknown): unknown
                        return old
                    end,
                    validate = function(value: unknown): boolean
                        return type(value) == "number"
                    end,
                },
            },
        })
        local _, _, problem = runMigrations(slices.slices.level, 3, {}, true)
        local detail = problem or ""
        expect.truthy(string.find(detail, 'step "check"', 1, true) ~= nil, detail)
        expect.truthy(string.find(detail, "no validator: double, as-text", 1, true) ~= nil, detail)
    end)

    spec.test("a validator that raises refuses the step with its error", function(expect)
        local slices: SliceTypes.Registry = { slices = {}, order = {} }
        declareSlice(slices, {
            key = "level",
            default = 1,
            migrations = {
                {
                    name = "same",
                    up = function(old: unknown): unknown
                        return old
                    end,
                    validate = function(): boolean
                        error("the validator broke")
                    end,
                },
            },
        })
        local _, _, problem = runMigrations(slices.slices.level, 3, {}, true)
        expect.truthy(string.find(problem or "", "the validator broke", 1, true) ~= nil)
    end)
end
