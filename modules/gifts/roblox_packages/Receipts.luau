-- The dependency of the same name, as pesde links it (`lune run links` writes this file).
local module = require("../../../modules/receipts")
export type ReceiptInfo = module.ReceiptInfo
export type Answer = module.Answer
export type Decision = module.Decision
export type Grant = module.Grant
export type Config = module.Config
export type Receipts = module.Receipts
return module
