-- Types of the check of the shared mode's answers (`checkSharedAnswers`): what one operation of the
-- game on a shared value was, read from the events of `useShared`, and the inputs of the
-- sequential models of the three objects it judges.

export type SharedKind = "deposit" | "withdraw" | "join" | "leave" | "hatch"

-- One operation the library accepted: its move id, its player, its amount (1 when it has none),
-- the sequence number and time of its call (the event that says it was accepted) and, once it
-- settled, of its return with the result (`sharedEnd`: "done", or "<status>:<reason>").
export type SharedCall = {
    id: string,
    kind: SharedKind,
    user: number,
    amount: number,
    call: number,
    callAt: number,
    ret: number?,
    retAt: number?,
    result: string?,
}

-- The guild's bank: a deposit, a withdrawal, or the read of what it holds at rest.
export type BankInput = { kind: "deposit" | "withdraw" | "read", amount: number }

-- The guild's members, by user id as text, as the key holds them.
export type Members = { [string]: boolean }
export type MembersInput = { kind: "join" | "leave" | "read", user: string }

-- The counter of eggs.
export type CounterInput = { kind: "hatch" | "read" }

return nil
