-- Types of the examples of the Reading data page.

-- What the pieces of `readingData` build, for its spec.
export type Reads = {
    balanceOf: (player: { UserId: number }) -> number?,
    balanceWhenLoaded: (player: { UserId: number }) -> number?,
    balanceOfAnyone: (userId: number) -> number?,
    stop: () -> (),
}

return nil
