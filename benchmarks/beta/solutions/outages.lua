local windows = json.read("input/windows.json")
assert(#windows <= 100 and json.encode(windows):sub(1,1) == "[")
for _, row in ipairs(windows) do
    assert(type(row.service) == "string" and row.service ~= "")
    row.start, row.stop = time.parse(row.start), time.parse(row.stop)
    assert(row.stop > row.start)
end
table.sort(windows, function(a,b)
    if a.service == b.service then return a.start < b.start end
    return a.service < b.service
end)
-- The current tail is the only interval that can overlap the next start.
local merged, total = json.array(), 0
for _, row in ipairs(windows) do
    local tail = merged[#merged]
    if tail and tail.service == row.service and tail.stop >= row.start then
        tail.stop = math.max(tail.stop, row.stop)
    else
        table.insert(merged, {service=row.service,start=row.start,stop=row.stop})
    end
end
for _, row in ipairs(merged) do total = total + (row.stop - row.start) end
rover.result({windows=merged,total_ms=total})
