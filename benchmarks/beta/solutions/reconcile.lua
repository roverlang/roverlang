local invoices, payments, ids = {}, {}, {}
local function ingest(file, totals, unique)
    local rows = csv.decode(fs.read("input/" .. file .. ".csv"))
    assert(#rows <= 1001 and rows[1] and #rows[1] == 2 and rows[1][1] == "id" and rows[1][2] == "cents")
    for i = 2, #rows do
        local id, raw = table.unpack(rows[i])
        assert(id ~= "" and raw:match("^%d+$"))
        local cents = assert(tonumber(raw))
        assert(cents <= 1000000000 and (not unique or not totals[id]))
        totals[id] = (totals[id] or 0) + cents
        ids[id] = true
    end
end
ingest("invoices", invoices, true)
ingest("payments", payments, false)
local exceptions, matched = json.array(), 0
for id in pairs(ids) do
    local invoice, paid = invoices[id], payments[id]
    if invoice == paid then
        matched = matched + 1
    else
        local kind = not invoice and "orphan" or not paid and "unpaid" or "balance"
        table.insert(exceptions, {id=id, kind=kind, delta=(invoice or 0)-(paid or 0)})
    end
end
table.sort(exceptions, function(a,b) return a.id < b.id end)
rover.result({matched=matched, exceptions=exceptions})
