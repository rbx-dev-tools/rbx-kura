-- Constants of the check of the shared mode's answers (`checkSharedAnswers`).

return {
    -- The answers the models give, as the game records them in `sharedEnd`: "done", or the reason
    -- of a refusal after "failed:". The test game's operations refuse by returning nil (the guild
    -- is full, the bank lacks the coins), which the module answers with the reason `Refused`.
    DONE = "done",
    REFUSED = "Refused",
    -- The prefix of a result refused for good; any other result but "done" leaves the outcome
    -- unknown ("unresolved:SessionEnded", "unresolved:Unresolved").
    FAILED = "failed:",
}
