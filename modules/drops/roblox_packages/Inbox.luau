-- The dependency of the same name, as pesde links it (`lune run links` writes this file).
local module = require("../../../modules/inbox")
export type Delivery = module.Delivery
export type OperationRef = module.OperationRef
export type TransferDefinition = module.TransferDefinition
export type Transfer = module.Transfer
export type Config = module.Config
export type Inbox = module.Inbox
export type Swept = module.Swept
return module
