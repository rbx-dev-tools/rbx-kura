-- The linearizability checker on histories written by hand, with a register of coins as the model:
-- a deposit adds, a withdrawal takes or is refused when the coins lack, a read answers the coins.
local LinearizableTypes = require("./LinearizableTypes")
local SpecTypes = require("../spec/SpecTypes")
local checkLinearizable = require("./checkLinearizable")
local searchLinearization = require("./searchLinearization")

type Input = { kind: "deposit" | "withdraw" | "read", amount: number }
type Operation = LinearizableTypes.Operation<Input>

local coins: LinearizableTypes.Model<number, Input> = {
    init = 0,
    step = function(held: number, input: Input): (number, string)
        if input.kind == "deposit" then
            return held + input.amount, "done"
        elseif input.kind == "withdraw" then
            if held < input.amount then
                return held, "Refused"
            end
            return held - input.amount, "done"
        end
        return held, `coins {held}`
    end,
    key = function(held: number): string
        return `coins {held}`
    end,
}

-- An operation from `call` to `ret` (nil: its outcome is unknown) answered `output`.
local function op(
    id: string,
    kind: "deposit" | "withdraw" | "read",
    amount: number,
    call: number,
    ret: number?,
    output: string?
): Operation
    return {
        id = id,
        call = call,
        ret = if ret ~= nil and output ~= nil then ret else math.huge,
        input = { kind = kind, amount = amount },
        output = if ret ~= nil then output else nil,
        text = `{kind} {id} of {amount}`,
    }
end

return function(spec: SpecTypes.Spec)
    spec.test("a sequential history whose answers the model gives is linearizable", function(expect)
        local verdict = checkLinearizable({
            op("d1", "deposit", 10, 1, 2, "done"),
            op("w1", "withdraw", 4, 3, 4, "done"),
            op("w2", "withdraw", 7, 5, 6, "Refused"),
            op("r", "read", 0, 7, 7, "coins 6"),
        }, coins)
        expect.equal(verdict.phase, "linearizable")
    end)

    spec.test("overlapping operations may take any order between their call and return", function(expect)
        -- The withdrawal returned before the deposit did, but they overlap: the deposit went first.
        local verdict = checkLinearizable({
            op("d1", "deposit", 10, 1, 4, "done"),
            op("w1", "withdraw", 10, 2, 3, "done"),
        }, coins)
        expect.equal(verdict.phase, "linearizable")
    end)

    spec.test("an answer real time rules out is a violation, narrowed and drawn", function(expect)
        -- The withdrawal returned done before the deposit was even called.
        local verdict = checkLinearizable({
            op("w1", "withdraw", 10, 1, 2, "done"),
            op("d1", "deposit", 10, 3, 4, "done"),
        }, coins)
        expect.equal(verdict.phase, "violated")
        expect.equal(verdict.stuck, "w1")
        expect.equal(verdict.conflict, { "w1" }, "the deposit came too late to matter")
        expect.equal(verdict.tried, { "coins 0" })
        expect.truthy(
            string.find(verdict.timeline, "withdraw w1 of 10 -> done  <- no order gives this answer", 1, true) ~= nil,
            verdict.timeline
        )
    end)

    spec.test(
        "a refusal while every order had the coins is a violation, drawn with what ran alongside",
        function(expect)
            local history: { Operation } = {
                op("d1", "deposit", 10, 1, 2, "done"),
                op("d2", "deposit", 3, 3, 9, "done"),
                op("w1", "withdraw", 2, 4, 5, "done"),
                op("w2", "withdraw", 5, 6, 8, "Refused"),
                op("w3", "withdraw", 1, 7, 10, "done"),
                op("d3", "deposit", 1, 11, 12, "done"),
                op("r", "read", 0, 13, 13, "coins 11"),
            }
            local verdict = checkLinearizable(history, coins)
            expect.equal(verdict.phase, "violated")
            expect.equal(verdict.stuck, "w2")
            -- Every other answer is one the model gives in any order: the refusal conflicts alone.
            expect.equal(verdict.conflict, { "w2" })
            expect.truthy(#verdict.tried > 0, "the states it was refused in")
            for _, state in verdict.tried do
                local held = tonumber(string.sub(state, 7)) or 0
                expect.truthy(held >= 5, `refused with {state}`)
            end
            expect.truthy(
                string.find(verdict.timeline, "deposit d2 of 3 -> done (ran alongside)", 1, true) ~= nil,
                verdict.timeline
            )
            expect.truthy(string.find(verdict.timeline, "d3", 1, true) == nil, "called after the refusal returned")
        end
    )

    spec.test("an operation of unknown outcome may apply at any point after its call", function(expect)
        -- It applied before the withdrawal that needed it.
        expect.equal(
            checkLinearizable({
                op("d1", "deposit", 10, 1, nil, nil),
                op("w1", "withdraw", 10, 5, 6, "done"),
            }, coins).phase,
            "linearizable"
        )
        -- It applied after a refusal it would have prevented, and before the read.
        expect.equal(
            checkLinearizable({
                op("d1", "deposit", 10, 1, nil, nil),
                op("w1", "withdraw", 10, 5, 6, "Refused"),
                op("r", "read", 0, 7, 7, "coins 10"),
            }, coins).phase,
            "linearizable"
        )
        -- Or never.
        expect.equal(
            checkLinearizable({
                op("d1", "deposit", 10, 1, nil, nil),
                op("r", "read", 0, 7, 7, "coins 0"),
            }, coins).phase,
            "linearizable"
        )
    end)

    spec.test("an operation of unknown outcome does not apply before its call", function(expect)
        local verdict = checkLinearizable({
            op("w1", "withdraw", 10, 1, 2, "done"),
            op("d1", "deposit", 10, 3, nil, nil),
        }, coins)
        expect.equal(verdict.phase, "violated")
        expect.equal(verdict.stuck, "w1")
        expect.truthy(
            string.find(verdict.timeline, "deposit d1 of 10 -> unknown", 1, true) == nil,
            "not in the conflict"
        )
    end)

    spec.test("the timeline draws an unknown outcome to the end", function(expect)
        local verdict = checkLinearizable({
            op("d1", "deposit", 10, 1, nil, nil),
            op("w1", "withdraw", 5, 2, 3, "done"),
            op("w2", "withdraw", 6, 4, 5, "done"),
        }, coins)
        expect.equal(verdict.phase, "violated")
        -- The deposit's outcome is free already: the two withdrawals conflict, it ran alongside.
        expect.equal(verdict.conflict, { "w1", "w2" })
        local first = string.split(verdict.timeline, "\n")[1]
        expect.equal(string.sub(first, 1, 2), "|=", first)
        expect.truthy(string.find(first, ">| deposit d1 of 10 -> unknown", 1, true) ~= nil, first)
    end)

    spec.test("the search gives up past its budget, and says so", function(expect)
        local history: { Operation } = {}
        for index = 1, 12 do
            table.insert(history, op(`d{index}`, "deposit", index, 1, nil, nil))
        end
        table.insert(history, op("r", "read", 0, 2, 2, "coins 1000"))
        expect.equal(searchLinearization(history, coins, 50).phase, "undecided")
        expect.equal(searchLinearization(history, coins, 1000000).phase, "violated")
    end)
end
