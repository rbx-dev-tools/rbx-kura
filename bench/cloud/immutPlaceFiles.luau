-- The files of the place of the immutability suite on the real engine: every source the study's
-- entries need, once as it is under `plain/` and once with `--!native` as its first line under
-- `native/`, and the Rojo project that puts both in `ServerStorage.immutability`. The two copies
-- differ by that one line only, so the engine runs the same code compiled two ways.
local ImmutFormat = require("../immutability/ImmutFormat")

local PROJECT = [[{
  "name": "immutability",
  "tree": {
    "$className": "DataModel",
    "ServerStorage": {
      "immutability": {
        "$className": "Folder",
        "plain": { "$path": "plain" },
        "native": { "$path": "native" }
      }
    }
  }
}
]]

local function immutPlaceFiles(paths: { string }, readFile: (path: string) -> string): { [string]: string }
    local files: { [string]: string } = { ["immutability.project.json"] = PROJECT }
    for _, path in paths do
        local source = readFile(path)
        files[`plain/{path}`] = source
        files[`native/{path}`] = `{ImmutFormat.NATIVE_DIRECTIVE}\n{source}`
    end
    return files
end

return immutPlaceFiles
