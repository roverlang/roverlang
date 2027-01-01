local budget = rover.input().budget_ms
assert(math.type(budget) == "integer" and budget >= 0 and budget <= 1000000)
local rows = csv.decode(fs.read("input/timings.csv"))
assert(#rows <= 501 and #rows[1] == 2 and rows[1][1] == "service" and rows[1][2] == "ms")
local times, slow = {}, json.array()
for i = 2, #rows do
    local name, raw = table.unpack(rows[i])
    assert(#rows[i] == 2 and name ~= "" and raw:match("^%d+$"))
    local ms = assert(tonumber(raw))
    assert(ms <= 1000000)
    times[name] = times[name] or {}
    table.insert(times[name],ms)
end
for name, values in pairs(times) do
    table.sort(values)
    -- Integer ceiling avoids rounding at exact multiples of 20 samples.
    local p95 = values[(95 * #values + 99) // 100]
    if p95 > budget then table.insert(slow,{service=name,p95=p95}) end
end
table.sort(slow,function(a,b) return a.service < b.service end)
rover.result({slow=slow,samples=#rows-1})
