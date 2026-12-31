local db, data = "warehouse.db", rover.input()
local id, lines = data.batch, data.lines
assert(type(id) == "string" and id ~= "" and #lines >= 1 and #lines <= 50)
local payload = json.encode(lines)
local prior = sqlite.query(db, "SELECT payload FROM batches WHERE id=?", {id})
-- Replay takes precedence over checking remaining stock.
if #prior > 0 then
    assert(prior[1].payload == payload, "conflicting batch")
    rover.result({status="replayed"})
    return
end
local used, batch = {}, {{sql="INSERT INTO batches VALUES (?,?)", params={id,payload}}}
for _, line in ipairs(lines) do
    local sku, qty = line.sku, line.qty
    assert(type(sku) == "string" and sku ~= "" and not used[sku])
    assert(math.type(qty) == "integer" and qty > 0 and qty <= 1000)
    used[sku] = true
    assert(#sqlite.query(db, "SELECT sku FROM stock WHERE sku=?", {sku}) == 1)
    table.insert(batch, {sql="UPDATE stock SET available=available-? WHERE sku=?", params={qty,sku}})
end
-- The CHECK constraint rolls back earlier updates and the batch marker together.
sqlite.transaction(db, batch)
rover.result({status="applied"})
