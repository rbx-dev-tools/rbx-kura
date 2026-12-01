--!nocheck
--!nolint
-- The entry of the playtest server: builds the harness over the real engine and leaves it where
-- the runner's eval calls find it. The game itself starts when the runner configures a run, or,
-- on the arrival place of the `teleport` scenario, when a teleported player brings the run.
local ServerStorage = game:GetService("ServerStorage")

local studio = ServerStorage.bench.studio
local arriveFromTeleport = require(studio.arriveFromTeleport)
local createHarness = require(studio.createHarness)
local live = require(studio.live)
local robloxEngine = require(studio.place.robloxEngine)
local studioScenarios = require(studio.studioScenarios)

local engine = robloxEngine()
live.harness = createHarness(engine, studioScenarios)
arriveFromTeleport(engine, live.harness)
