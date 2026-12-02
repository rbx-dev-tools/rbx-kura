-- The dependency of the same name, as pesde links it (`lune run links` writes this file).
local module = require("../../../modules/inbox")
export type Delivery = module.Delivery
export type OperationRef = module.OperationRef
export type TransferDefinition = module.TransferDefinition
export type Transfer = module.Transfer
export type Limits = module.Limits
export type Config = module.Config
export type DepositOutcome = module.DepositOutcome
export type DeliveryAnswer = module.DeliveryAnswer
export type DepositDecision = module.DepositDecision
export type CreditOutcome = module.CreditOutcome
export type Source = module.Source
export type State = module.State
export type Inbox = module.Inbox
export type DepositSeen = module.DepositSeen
export type Swept = module.Swept
return module
