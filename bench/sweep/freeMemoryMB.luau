-- The memory the host has free for new processes, in megabytes, or nil when it cannot be read:
-- `MemAvailable` on Linux, the free physical memory on Windows, nothing elsewhere.
local fs = require("@lune/fs")
local process = require("@lune/process")

local function freeMemoryMB(): number?
    if fs.isFile("/proc/meminfo") then
        local kilobytes = tonumber(string.match(fs.readFile("/proc/meminfo"), "MemAvailable:%s*(%d+)"))
        return if kilobytes then kilobytes / 1024 else nil
    end
    if process.os == "windows" then
        local query = "(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory"
        local ok, result = pcall(process.exec, "powershell", { "-NoProfile", "-Command", query }, nil)
        local kilobytes = if ok and result.ok then tonumber(string.match(result.stdout, "%d+")) else nil
        return if kilobytes then kilobytes / 1024 else nil
    end
    return nil
end

return freeMemoryMB
