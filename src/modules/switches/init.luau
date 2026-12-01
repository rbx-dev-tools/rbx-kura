-- The entry of the switches module (requirement X1): features turned off live from one key. A
-- game requires this folder, never a file inside it.
local SwitchTypes = require("@self/SwitchTypes")
local createSwitches = require("@self/createSwitches")

export type Switches = SwitchTypes.Switches
export type Config = SwitchTypes.Config
export type Ports = SwitchTypes.Ports

return table.freeze({
    createSwitches = createSwitches,
})
