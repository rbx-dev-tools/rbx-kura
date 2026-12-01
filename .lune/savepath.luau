-- Times the save path of the core on a large record, in Lune (requirement E7, design 23.5):
--
--   lune run savepath              a record of one megabyte
--   lune run savepath -- <bytes>   another size
--
-- The JSON encoder is the bench's emulation of HttpService:JSONEncode, plain Luau: the engine's own
-- is faster. The same measure runs on a real server as the measurement `savePathLargeRecord` of
-- the conformance suite.
local encodeRobloxJson = require("../bench/fakes/encodeRobloxJson")
local measureSavePath = require("../bench/conformance/real/measureSavePath")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local bytes = tonumber(process.args[1]) or 1024 * 1024
local measured = measureSavePath(encodeRobloxJson, os.clock, function() end, bytes)
stdio.write(string.format("record of %d bytes of JSON, %d items\n", measured.recordBytes, measured.items))
for _, step in { "validate", "sizeChanged", "sizeRenewal", "encodeWhole", "estimate", "copy", "freeze" } do
    stdio.write(string.format("  %-12s %9.3f ms\n", step, measured[step]))
end
process.exit(0)
