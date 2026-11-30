-- Constants of the conformance case `refusesInvalidUtf8` (docs/values.md, section 1).
return table.freeze({
    -- Byte sequences that are not UTF-8, each between "a" and "z" in the string written. Lune 0.10.4
    -- refuses every one of them in utf8.len and in its JSON encoder (measured by the coordinator);
    -- isStorable relies on utf8.len to refuse them before a save.
    INVALID = table.freeze({
        { name = "lone continuation byte", bytes = "\x80" },
        { name = "truncated 2-byte sequence", bytes = "\xC3" },
        { name = "truncated 3-byte sequence", bytes = "\xE2\x82" },
        { name = "overlong slash in 2 bytes", bytes = "\xC0\xAF" },
        { name = "overlong slash in 3 bytes", bytes = "\xE0\x80\xAF" },
        { name = "encoded surrogate D800", bytes = "\xED\xA0\x80" },
        { name = "encoded surrogate DFFF", bytes = "\xED\xBF\xBF" },
        { name = "code point above U+10FFFF", bytes = "\xF4\x90\x80\x80" },
        { name = "5-byte form", bytes = "\xF8\x88\x80\x80\x80" },
        { name = "byte FF", bytes = "\xFF" },
    }),
    -- Valid strings: a NUL byte inside, which utf8.len accepts, and two characters of 2 and 4 bytes.
    VALID = table.freeze({
        { name = "NUL byte inside", bytes = "\0" },
        { name = "e acute", bytes = "\u{E9}" },
        { name = "emoji", bytes = "\u{1F600}" },
    }),
    -- Strings whose JSONEncode text tells how it escapes, for the size estimated with no encoder
    -- (estimateBytes counts them as standard JSON).
    ESCAPES = table.freeze({
        { name = "quote", bytes = '"' },
        { name = "backslash", bytes = "\\" },
        { name = "slash", bytes = "/" },
        { name = "newline", bytes = "\n" },
        { name = "tab", bytes = "\t" },
        { name = "control 01", bytes = "\1" },
        { name = "delete", bytes = "\127" },
        { name = "e acute", bytes = "\u{E9}" },
    }),
})
