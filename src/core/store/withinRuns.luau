-- The runs of `host.within` under way in this copy of the library, by the thread each runs in,
-- with the instance that runs it (`runWithin`). What a run changes is saved with that instance's
-- records only, in the same write as what `settle` adds (the purchase id of a grant): a change it
-- made in another instance would leave in another write, and a crash between the two would lose
-- it or grant it again (review m145, point 3). So every other instance refuses a change made from
-- such a thread (`refuseForeignChange`).
--
-- The second table of the library kept across instances, after `serverShareOf`, and it is why: the
-- instance that refuses is not the one that runs, and two instances share nothing else in every
-- shape a game makes them (one services object, or one per instance). Keyed by thread and weak, so
-- an entry never outlives its run, and threads of different instances or servers never meet.
local LibraryFormat = require("../../libraries/LibraryFormat")
local SessionTypes = require("../session/SessionTypes")

local runs: { [thread]: SessionTypes.Context } = {}
setmetatable(runs, LibraryFormat.WEAK_KEYS)

return runs
