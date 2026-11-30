-- Constants of the codecs module (requirement S4, design 10).
return table.freeze({
    -- The nine rotation components of a CFrame that does not rotate, in the order of
    -- `GetComponents`. A CFrame with this rotation is stored as its position alone.
    IDENTITY_ROTATION = table.freeze({ 1, 0, 0, 0, 1, 0, 0, 0, 1 }),
    -- How many numbers a stored CFrame holds: its position alone, or all its components.
    CFRAME_SHORT = 3,
    CFRAME_FULL = 12,
})
