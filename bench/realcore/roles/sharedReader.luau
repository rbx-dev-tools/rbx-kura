-- `shared`, the reader: once every writer said it is done, read the counter past what this server
-- saw (requirement P6). It must hold every addition that settled done, and no more than were made.
local CoreRunFormat = require("../CoreRunFormat")
local CoreRunTypes = require("../CoreRunTypes")

local function sharedReader(stage: CoreRunTypes.Stage)
    for _, role in CoreRunFormat.SHARED_ROLES do
        local met = stage.sync.await(`shared.done.{role}`, CoreRunFormat.SHARED_WAIT_SECONDS)
        stage.emit(CoreRunFormat.SHARED, "met", { mark = `shared.done.{role}`, met = met ~= nil })
        if met == nil then
            return
        end
    end
    stage.wait(CoreRunFormat.SHARED_READ_SECONDS + 0.5)
    local read = stage.counter.readAsync(CoreRunFormat.SHARED_ID)
    if read.ok then
        stage.emit(CoreRunFormat.SHARED, "count", { ok = true, count = read.value.count })
    else
        stage.emit(CoreRunFormat.SHARED, "count", { ok = false, reason = read.reason })
    end
end

return sharedReader
