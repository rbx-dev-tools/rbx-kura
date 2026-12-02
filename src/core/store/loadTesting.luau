-- The entry `testing/` (requirements A8, A15), loaded only when a game's spec asks for it: the
-- graph of the main entry never runs the memory world, and a game that installed the library as a
-- package reaches the entry through the package it already has:
--
--   local Testing = Kura.loadTesting()
--   local world = Testing.createMemoryWorld()
local function loadTesting()
    return require("../../testing")
end

return loadTesting
