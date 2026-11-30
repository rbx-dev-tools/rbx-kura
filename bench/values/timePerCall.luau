-- Microseconds of CPU per call of `body`, over `rounds` calls. `prepare` runs before each call,
-- out of the timing, and hands it its argument: a fresh copy to freeze, for instance.
local function timePerCall<A>(rounds: number, prepare: () -> A, body: (argument: A) -> ()): number
    local spent = 0
    for _ = 1, rounds do
        local argument = prepare()
        local started = os.clock()
        body(argument)
        spent += os.clock() - started
    end
    return spent / rounds * 1e6
end

return timePerCall
