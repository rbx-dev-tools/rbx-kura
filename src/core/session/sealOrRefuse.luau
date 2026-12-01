-- Seals the declarations of an instance before its first load (requirements S6, A15, design
-- 30.6), and says whether every load must be refused. Declarations that cannot work together
-- raise in Studio and in the test world, naming the step and where it was declared. On a live
-- server they are reported once and every load is refused with "MigrationFailed" before any read,
-- so no record is read and no player gets a partial migration; each refusal is counted.
local SessionTypes = require("./SessionTypes")
local sealDeclarations = require("../slices/sealDeclarations")

local function sealOrRefuse(context: SessionTypes.Context): boolean
    local problem = sealDeclarations(context.slices)
    if problem == nil then
        return false
    elseif context.environment ~= "live" then
        error(problem, 0)
    end
    local seal = context.slices.seal
    if seal ~= nil and not seal.reported then
        seal.reported = true
        context.services.report.fail(`the declarations of the slices cannot work together: {problem}`)
    end
    context.services.report.count("slices.unsealed", 1)
    return true
end

return sealOrRefuse
