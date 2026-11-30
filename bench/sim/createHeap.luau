-- A binary min-heap of timed entries, ordered by time, then by a seeded tie-break, then by
-- insertion order, so the order is total and the same for the same seed.

export type Entry<T> = {
    at: number,
    tie: number,
    seq: number,
    item: T,
}

export type Heap<T> = {
    push: (entry: Entry<T>) -> (),
    pop: () -> Entry<T>?,
    peek: () -> Entry<T>?,
    size: () -> number,
}

local function before<T>(a: Entry<T>, b: Entry<T>): boolean
    if a.at ~= b.at then
        return a.at < b.at
    end
    if a.tie ~= b.tie then
        return a.tie < b.tie
    end
    return a.seq < b.seq
end

local function createHeap<T>(): Heap<T>
    local entries: { Entry<T> } = {}

    local function push(entry: Entry<T>)
        local index = #entries + 1
        entries[index] = entry
        while index > 1 do
            local parent = index // 2
            if not before(entries[index], entries[parent]) then
                break
            end
            entries[index], entries[parent] = entries[parent], entries[index]
            index = parent
        end
    end

    local function pop(): Entry<T>?
        local count = #entries
        if count == 0 then
            return nil
        end
        local top = entries[1]
        entries[1] = entries[count]
        entries[count] = nil
        count -= 1
        local index = 1
        while true do
            local left, right, smallest = index * 2, index * 2 + 1, index
            if left <= count and before(entries[left], entries[smallest]) then
                smallest = left
            end
            if right <= count and before(entries[right], entries[smallest]) then
                smallest = right
            end
            if smallest == index then
                break
            end
            entries[index], entries[smallest] = entries[smallest], entries[index]
            index = smallest
        end
        return top
    end

    return {
        push = push,
        pop = pop,
        peek = function(): Entry<T>?
            return entries[1]
        end,
        size = function(): number
            return #entries
        end,
    }
end

return createHeap
