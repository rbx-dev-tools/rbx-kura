-- A plain numeric loop, the probe of native code generation: compiled natively, it runs several
-- times faster than in the interpreter, so the ratio of its two times tells whether `--!native`
-- took effect. Gives the result so the loop cannot be dropped.
local function spinProbe(count: number): number
    local value = 0
    for index = 1, count do
        value = value * 0.5 + index % 7
    end
    return value
end

return spinProbe
