-- Sets each case's outcome on the real service against its outcome on the fake, in the order of
-- `names`. The fake exists to behave like the service, so the verdict is about both:
--
--   pass        passed on the real service and on the fake
--   divergence  passed on one and failed on the other: the fake does not model the service there
--   fail        failed on both
--   skipped     not run on the real service, with the reason
--   missing     the task ended before it reported the case
local CloudTypes = require("./CloudTypes")
local RealTypes = require("../conformance/real/RealTypes")

local function compareResults(
    names: { string },
    real: { RealTypes.CaseRecord },
    fake: { CloudTypes.FakeResult }
): { CloudTypes.CaseRow }
    local realByName: { [string]: RealTypes.CaseRecord } = {}
    for _, record in real do
        realByName[record.name] = record
    end
    local fakeByName: { [string]: CloudTypes.FakeResult } = {}
    for _, result in fake do
        fakeByName[result.name] = result
    end

    local rows: { CloudTypes.CaseRow } = {}
    for _, name in names do
        local record, simulated = realByName[name], fakeByName[name]
        local verdict: CloudTypes.Verdict, detail = "pass", ""
        if record == nil then
            verdict, detail = "missing", "the task reported nothing for this case"
        elseif record.status == "skipped" then
            verdict, detail = "skipped", record.message or ""
        elseif simulated == nil then
            verdict, detail = "divergence", `real: {record.status}; fake: not run`
        elseif record.status == "pass" and not simulated.ok then
            verdict, detail = "divergence", `real: pass; fake: {simulated.message or "failed"}`
        elseif record.status == "fail" and simulated.ok then
            verdict, detail = "divergence", `real: {record.message or "failed"}; fake: pass`
        elseif record.status == "fail" then
            verdict, detail = "fail", `real: {record.message or "failed"}; fake: {simulated.message or "failed"}`
        end
        table.insert(rows, {
            name = name,
            verdict = verdict,
            detail = detail,
            seconds = if record then record.seconds else 0,
        })
    end
    return rows
end

return compareResults
