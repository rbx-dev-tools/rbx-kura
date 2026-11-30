-- The mutants of the transactions module: each one changes one place of `src/modules/transactions`
-- and must make a spec fail. `lune run mutate` applies one at a time (see `.lune/mutate.luau`).
-- `old` is found as plain text and must be there exactly once, so a mutant that no longer matches
-- the code is an error, not a silent pass. `model` names the broken variant of spec/broken the
-- mutant is the Luau form of.
--
-- The list is in three files, by what the code works on: the keys, the sessions, then the
-- reservation of the slices and what ends it.
local TradeTypes = require("./TradeTypes")
local mutantsOfKeys = require("./mutantsOfKeys")
local mutantsOfReservations = require("./mutantsOfReservations")
local mutantsOfSessions = require("./mutantsOfSessions")

local mutants: { TradeTypes.Mutant } = table.clone(mutantsOfKeys)
table.move(mutantsOfSessions, 1, #mutantsOfSessions, #mutants + 1, mutants)
table.move(mutantsOfReservations, 1, #mutantsOfReservations, #mutants + 1, mutants)

return mutants
