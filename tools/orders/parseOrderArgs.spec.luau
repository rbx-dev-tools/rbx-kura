-- The command line of `lune run order`: the three kinds, the options, the key from an option or
-- the environment, and refusals that never quote the key.
local SpecTypes = require("../../bench/spec/SpecTypes")
local parseOrderArgs = require("./parseOrderArgs")

local KEY = "test-key-0000-not-a-real-key"
local ENV: { [string]: string? } = { ROBLOX_API_KEY = KEY }

return function(spec: SpecTypes.Spec)
    spec.test("an apply order with its arguments, key from the environment", function(expect)
        local command = parseOrderArgs(
            { "--", "1234567890", "mygame.players.production.v1", "1234567890", "Admin.giveCoins", "100", "ticket-1" },
            ENV
        )
        expect.equal(command, {
            target = { universeId = "1234567890", store = "mygame.players.production.v1", key = "u1234567890" },
            orderId = "ticket-1",
            request = { kind = "apply", by = "support", operation = "Admin.giveCoins", args = 100 },
            apiKey = KEY,
        })
    end)

    spec.test("hold and lift, and the options", function(expect)
        local command = parseOrderArgs({
            "1234567890",
            "mygame.players.production.v1",
            "1234567890",
            "hold",
            "null",
            "ticket-2",
            "--by",
            "fraud",
            "--note",
            "chargeback",
            "--key",
            "u1234567890.tqa",
            "--api-key",
            "other-key-not-real",
        }, {})
        expect.equal(command and command.request, { kind = "hold", by = "fraud", note = "chargeback" })
        expect.equal(command and command.target.key, "u1234567890.tqa")
        expect.equal(command and command.apiKey, "other-key-not-real")
        local lift = parseOrderArgs({ "1", "s", "2", "lift", "null", "t" }, ENV)
        expect.equal(lift and lift.request.kind, "lift")
    end)

    spec.test("what cannot be read is refused without the key", function(expect)
        local cases: { { args: { string }, env: { [string]: string? } } } = {
            { args = { "1", "s", "2", "Op.x", "1" }, env = ENV },
            { args = { "x1", "s", "2", "Op.x", "1", "t" }, env = ENV },
            { args = { "1", "s", "u2", "Op.x", "1", "t" }, env = ENV },
            { args = { "1", "s", "2", "Op.x", "{", "t" }, env = ENV },
            { args = { "1", "s", "2", "hold", "3", "t" }, env = ENV },
            { args = { "1", "s", "2", "Op.x", "1", "t", "--by" }, env = ENV },
            { args = { "1", "s", "2", "Op.x", "1", "t", "--force", "yes" }, env = ENV },
            { args = { "1", "s", "2", "Op.x", "1", "t" }, env = {} },
        }
        for index, case in cases do
            local command, problem = parseOrderArgs(case.args, case.env)
            expect.equal(command, nil, `case {index}`)
            expect.truthy(problem ~= nil and string.find(problem, KEY, 1, true) == nil, `case {index} says why`)
        end
    end)
end
