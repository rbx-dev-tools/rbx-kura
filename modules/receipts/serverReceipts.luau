-- The receipts modules of each server, by the write window its instances share (`services.writes`,
-- one per engine on Roblox): what tells a module that a product it has no handler for is handled
-- by the receipts of another store of the same server (`warnMisrouted`, review m145, point 5).
-- A server has one ProcessReceipt, and a game with two stores whose scripts each assign it keeps
-- the last assignment only.
--
-- Kept across instances on purpose: the modules of two stores share nothing else. Keyed by the
-- window and weak, and each list weak in its values too: a module reaches the window through its
-- host, so a strong list would keep its own key alive, and a bench worker would keep every server
-- it ever ran. Two servers of a test world never meet.
local ReceiptTypes = require("./ReceiptTypes")

local byServer: { [unknown]: { ReceiptTypes.Context } } = {}
setmetatable(byServer, { __mode = "k" })

return byServer
