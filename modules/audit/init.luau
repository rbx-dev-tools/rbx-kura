-- The audit module of Kura, a package of its own (docs/installation.md).
-- One event per operation applied, handed to a sink in batches (I2, I5).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local Audit = require(ServerStorage.Packages.Audit)
--   local audit = Audit.create(store, Audit.createAnalyticsSink(store))
--
-- Every type of `AuditTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local AuditTypes = require("@self/AuditTypes")
local createAnalyticsSink = require("@self/createAnalyticsSink")
local createAudit = require("@self/createAudit")
local mapEconomyEvents = require("@self/mapEconomyEvents")

export type Id = AuditTypes.Id
export type Cleanup = AuditTypes.Cleanup
export type Applied = AuditTypes.Applied
export type OperationEvent = AuditTypes.OperationEvent
export type EventContext = AuditTypes.EventContext
export type Batch = AuditTypes.Batch
export type Sink = AuditTypes.Sink
export type Ports = AuditTypes.Ports
export type Config = AuditTypes.Config
export type Stats = AuditTypes.Stats
export type Audit = AuditTypes.Audit
export type Analytics = AuditTypes.Analytics
export type EconomyCall = AuditTypes.EconomyCall
export type AnalyticsConfig = AuditTypes.AnalyticsConfig

return table.freeze({
    -- One event per operation applied, handed to a sink in batches (I2, I5).
    create = createAudit,
    -- A sink that sends the events to AnalyticsService (I5).
    createAnalyticsSink = createAnalyticsSink,
    -- The economy events of AnalyticsService one audit event stands for (I5); pure.
    mapEconomyEvents = mapEconomyEvents,
})
