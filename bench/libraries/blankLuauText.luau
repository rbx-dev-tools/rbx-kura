-- Luau source with every comment and every string literal replaced by spaces, newlines kept, so a
-- spec can search the code alone with patterns and still count lines. The expressions inside the
-- braces of an interpolated string are code, and are kept.
local function longBracketEnd(source: string, at: number): (number?, number?)
    -- At `[`, `[=`, `[==`... the level of a long bracket that opens here, and where it closes.
    local equals = string.match(source, "^%[(=*)%[", at)
    if equals == nil then
        return nil, nil
    end
    local close = "]" .. equals .. "]"
    local _, closing = string.find(source, close, at + #equals + 2, true)
    return #equals, closing or #source
end

local function blankLuauText(source: string): string
    local out: { string } = {}
    local length = #source
    local function blank(from: number, to: number)
        local text = string.sub(source, from, to)
        table.insert(out, (string.gsub(text, "[^\n]", " ")))
    end
    -- One entry per interpolated string still open around the code being read: the depth of the
    -- braces inside its current expression.
    local interpolations: { number } = {}
    local at = 1
    while at <= length do
        local char = string.sub(source, at, at)
        local open = #interpolations
        if char == "-" and string.sub(source, at, at + 1) == "--" then
            local _, closing = longBracketEnd(source, at + 2)
            local finish = closing or (string.find(source, "\n", at, true) or length + 1) - 1
            blank(at, finish)
            at = finish + 1
        elseif char == "[" and longBracketEnd(source, at) ~= nil then
            local _, closing = longBracketEnd(source, at)
            local finish = closing or length
            blank(at, finish)
            at = finish + 1
        elseif char == '"' or char == "'" then
            local finish = at + 1
            while finish <= length do
                local inner = string.sub(source, finish, finish)
                if inner == "\\" then
                    finish += 1
                elseif inner == char or inner == "\n" then
                    break
                end
                finish += 1
            end
            blank(at, math.min(finish, length))
            at = finish + 1
        elseif char == "`" or (char == "}" and open > 0 and interpolations[open] == 0) then
            -- The text of an interpolated string, from its start or the end of an expression, up
            -- to its end or the start of the next expression.
            if char == "}" then
                table.remove(interpolations)
            end
            local finish = at + 1
            local entered = false
            while finish <= length do
                local inner = string.sub(source, finish, finish)
                if inner == "\\" then
                    finish += 1
                elseif inner == "`" then
                    break
                elseif inner == "{" then
                    entered = true
                    break
                end
                finish += 1
            end
            blank(at, math.min(finish, length))
            if entered then
                table.insert(interpolations, 0)
            end
            at = finish + 1
        else
            if open > 0 and char == "{" then
                interpolations[open] += 1
            elseif open > 0 and char == "}" then
                interpolations[open] -= 1
            end
            table.insert(out, char)
            at += 1
        end
    end
    return table.concat(out)
end

return blankLuauText
