-- Reads the stored value of the switches key into name -> on or off (design 11.6).
--
--   absent key        the defaults of the game's configuration
--   a table           the defaults, then every entry of the value that is a name and a boolean
--   anything else     nil: the value cannot be read, which closes every switch
--
-- Entries that are not a boolean are left out without a complaint: a tool may keep notes of its
-- own beside the switches.
local Kura = require("./roblox_packages/Kura")
local asTable = Kura.internal.asTable

local function readSwitches(stored: unknown, defaults: { [string]: boolean }): { [string]: boolean }?
    local switches = table.clone(defaults)
    if stored == nil then
        return switches
    end
    local entries = asTable(stored)
    if entries == nil then
        return nil
    end
    for name, on in entries do
        if type(name) == "string" and type(on) == "boolean" then
            switches[name] = on
        end
    end
    return switches
end

return readSwitches
