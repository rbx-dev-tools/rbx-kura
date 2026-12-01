--!nocheck
--!nolint
-- The entry of the playtest server: builds the harness over the real engine and leaves it where
-- the runner's eval calls find it. The game itself starts when the runner configures a run.
local ServerStorage = game:GetService("ServerStorage")

local studio = ServerStorage.bench.studio
local createHarness = require(studio.createHarness)
local live = require(studio.live)
local robloxEngine = require(studio.place.robloxEngine)
local studioScenarios = require(studio.studioScenarios)

live.harness = createHarness(robloxEngine(), studioScenarios)
