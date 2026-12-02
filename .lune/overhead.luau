-- What the library keeps in a player's record besides the game's slices, against ProfileStore
-- (docs/bench.md, "Record overhead"). Run it from the repository root:
--
--   lune run overhead
--
-- It prints markdown tables: for each library, a fresh record of a game that uses the core only,
-- a typical one after an hour with purchases, gifts and an order, and the worst case with every
-- bound full. Lengths are exact JSON lengths, the same on every machine, and take a second.
local formatOverhead = require("../bench/overhead/formatOverhead")
local measureOverhead = require("../bench/overhead/measureOverhead")
local stdio = require("@lune/stdio")

stdio.write(formatOverhead(measureOverhead()) .. "\n")
