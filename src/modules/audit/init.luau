-- The entry of the audit module (requirements A4, I2, I5): a game requires this folder, never a
-- file inside it, and a game without an audit never loads it.
--
--   local Audit = require(ServerStorage.PlayerData.modules.audit)
--   local audit = Audit.createAudit(playerData, ports, config)
local AuditTypes = require("@self/AuditTypes")
local createAnalyticsSink = require("@self/createAnalyticsSink")
local createAudit = require("@self/createAudit")
local mapEconomyEvents = require("@self/mapEconomyEvents")

export type Audit = AuditTypes.Audit
export type Config = AuditTypes.Config
export type Ports = AuditTypes.Ports
export type Sink = AuditTypes.Sink
export type Batch = AuditTypes.Batch
export type OperationEvent = AuditTypes.OperationEvent
export type Analytics = AuditTypes.Analytics
export type AnalyticsConfig = AuditTypes.AnalyticsConfig

return table.freeze({
    createAudit = createAudit,
    createAnalyticsSink = createAnalyticsSink,
    mapEconomyEvents = mapEconomyEvents,
})
