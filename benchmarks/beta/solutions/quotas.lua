local function rows(file, field)
    local data = json.read("input/" .. file .. ".json")
    assert(#data <= 200 and json.encode(data):sub(1,1) == "[")
    for _, row in ipairs(data) do
        assert(type(row.team) == "string" and row.team ~= "")
        local n = row[field]
        assert(math.type(n) == "integer" and n >= 0 and n <= 1000000000)
    end
    return data
end
-- Start at minus the allowance so positive balances are exactly the excess.
local balance, over, total = {}, json.array(), 0
for _, row in ipairs(rows("quotas","limit")) do
    assert(not balance[row.team])
    balance[row.team] = -row.limit
end
for _, row in ipairs(rows("usage","bytes")) do
    balance[row.team] = assert(balance[row.team]) + row.bytes
    total = total + row.bytes
end
for name, amount in pairs(balance) do
    if amount > 0 then table.insert(over,{team=name,excess=amount}) end
end
table.sort(over,function(a,b)
    if a.excess == b.excess then return a.team < b.team end
    return a.excess > b.excess
end)
rover.result({over=over,total_bytes=total})
