-- The modules of a server of the adapter with its modules (`kura-modules`), on top of the
-- core: the audit when the bench listens to it, and the plug-in `rateLimit` (E6) on the gifts and
-- the chest deposits a player sends. The coins are a valuable of the slice, declared with it on
-- every server (`declareCoreSlice`): the inbox checks a credit against its debit on the amounts
-- the crediting server declares, so a server without them would see a credit that moved nothing.
local AdapterTypes = require("./AdapterTypes")
local CoreAdapterFormat = require("./CoreAdapterFormat")
local KuraTypes = require("../../src/KuraTypes")
local createCoreAudit = require("./createCoreAudit")
local createRateLimit = require("../../plugins/rateLimit/createRateLimit")

local function startCoreModules(store: KuraTypes.Store, auditSink: ((event: AdapterTypes.AuditEvent) -> ())?)
    if auditSink ~= nil then
        createCoreAudit(store, auditSink)
    end
    createRateLimit(store, { operations = CoreAdapterFormat.LIMITED_OPERATIONS })
end

return startCoreModules
