-- The dependency of the same name, as pesde links it (`lune run links` writes this file).
local module = require("../../../modules/receipts")
export type Id = module.Id
export type ReceiptInfo = module.ReceiptInfo
export type Answer = module.Answer
export type Decision = module.Decision
export type Grant = module.Grant
export type Config = module.Config
export type SessionState = module.SessionState
export type Context = module.Context
export type Receipts = module.Receipts
return module
