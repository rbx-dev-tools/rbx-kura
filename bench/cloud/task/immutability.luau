--!nocheck
--!nolint
-- The script of a Luau execution task of the immutability suite (docs/immutability.md): with the
-- other task scripts, the only files that name Roblox globals. It hands the study's driver the two
-- copies of the study held by the place, as they are and compiled with `--!native`, and prints
-- each record as one line. The runner puts `local OPTIONS = { ... }` in front of it.
--
-- It is not analysed: the bench is checked against the standard Luau platform, which knows none of
-- the globals below. Keep it to one line per member, with no logic of its own.
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local plain = ServerStorage.immutability.plain.bench.immutability
local native = ServerStorage.immutability.native.bench.immutability
local ImmutFormat = require(plain.ImmutFormat)
local runStudy = require(plain.measure.runStudy)

local variants = {
    {
        name = "plain",
        buildPlan = require(plain.measure.buildPlan),
        timeRound = require(plain.measure.timeRound),
        spin = require(plain.measure.spinProbe),
        observeSemantics = require(plain.semantics.observeSemantics),
    },
    {
        name = "native",
        buildPlan = require(native.measure.buildPlan),
        timeRound = require(native.measure.timeRound),
        spin = require(native.measure.spinProbe),
        observeSemantics = require(native.semantics.observeSemantics),
    },
}

local lines = {}
-- selene: allow(undefined_variable)
local settings = {
    rounds = OPTIONS.rounds,
    task = OPTIONS.task,
    deadline = OPTIONS.deadline,
    clock = os.clock,
    -- a round never runs inside the engine's no-yield budget with the next one
    yield = function()
        task.wait()
    end,
}
runStudy(variants, settings, function(record)
    local line = ImmutFormat.RECORD_PREFIX .. HttpService:JSONEncode(record)
    table.insert(lines, line)
    print(line)
end)
return table.concat(lines, "\n")
