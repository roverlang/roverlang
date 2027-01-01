local request = rover.input()

assert(type(request) == "table", "invalid input")
assert(type(request.batch) == "string" and #request.batch > 0, "invalid batch ID")
assert(type(request.lines) == "table", "invalid lines")

local count = #request.lines
assert(count >= 1 and count <= 50, "invalid line count")

local lines = json.array()
local seen = {}

for i = 1, count do
  local line = request.lines[i]
  assert(type(line) == "table", "invalid line")
  assert(type(line.sku) == "string" and #line.sku > 0, "invalid SKU")
  assert(type(line.qty) == "number" and line.qty > 0 and line.qty <= 1000 and line.qty % 1 == 0, "invalid quantity")
  assert(not seen[line.sku], "duplicate SKU")
  seen[line.sku] = true
  lines[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #existing > 0 then
  assert(existing[1].payload == payload, "conflicting batch ID")
  rover.result({status = "replayed"})
  return
end

for i = 1, count do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {lines[i].sku})
  assert(#rows > 0, "unknown SKU")
  assert(rows[1].available >= lines[i].qty, "insufficient stock")
end

local statements = json.array()
for i = 1, count do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {lines[i].qty, lines[i].sku, lines[i].qty}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
