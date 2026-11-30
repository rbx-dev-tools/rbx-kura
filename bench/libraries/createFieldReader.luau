-- A `FieldReader` over the fields of one decoded JSON object; `where` names the object in errors.
local LibraryTypes = require("./LibraryTypes")
local asTable = require("../../src/libraries/asTable")

local function createFieldReader(fields: { [unknown]: unknown }, where: string): LibraryTypes.FieldReader
    local read: { [string]: boolean } = {}

    -- The number a field holds as exact text (or as a JSON number), or nil when it holds none.
    local function numberIn(value: unknown): number?
        if type(value) == "string" or type(value) == "number" then
            return tonumber(value)
        end
        return nil
    end

    local reader: LibraryTypes.FieldReader = {
        number = function(name: string): number
            read[name] = true
            local value = numberIn(fields[name])
            if value == nil then
                error(`{where}.{name} is not a number`, 0)
            end
            return value
        end,
        optionalNumber = function(name: string): number?
            read[name] = true
            if fields[name] == nil then
                return nil
            end
            local value = numberIn(fields[name])
            if value == nil then
                error(`{where}.{name} is neither absent nor a number`, 0)
            end
            return value
        end,
        text = function(name: string): string
            read[name] = true
            local value = fields[name]
            if type(value) ~= "string" then
                error(`{where}.{name} is not a string`, 0)
            end
            return value
        end,
        optionalText = function(name: string): string?
            read[name] = true
            local value = fields[name]
            if value ~= nil and type(value) ~= "string" then
                error(`{where}.{name} is neither absent nor a string`, 0)
            end
            return if type(value) == "string" then value else nil
        end,
        boolean = function(name: string): boolean
            read[name] = true
            local value = fields[name]
            if type(value) ~= "boolean" then
                error(`{where}.{name} is not a boolean`, 0)
            end
            return value
        end,
        list = function(name: string): { unknown }
            read[name] = true
            local value = asTable(fields[name])
            if value == nil then
                error(`{where}.{name} is not a list`, 0)
            end
            local items: { unknown } = {}
            for key in value do
                if type(key) ~= "number" or key < 1 or key > #value or key % 1 ~= 0 then
                    error(`{where}.{name} is not a list`, 0)
                end
            end
            for index = 1, #value do
                items[index] = value[index]
            end
            return items
        end,
        object = function(name: string): { [unknown]: unknown }
            read[name] = true
            local value = asTable(fields[name])
            if value == nil then
                error(`{where}.{name} is not an object`, 0)
            end
            return value
        end,
        done = function()
            for key in fields do
                if type(key) ~= "string" or not read[key] then
                    error(`{where} has a field it should not: {tostring(key)}`, 0)
                end
            end
        end,
    }
    return reader
end

return createFieldReader
