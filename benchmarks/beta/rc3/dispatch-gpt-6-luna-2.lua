local input = rover.input()

assert(type(input) == "table", "invalid input")
assert(type(input.batch) == "string" and #input.batch > 0, "invalid batch")
assert(type(input.lines) == "table" and #input.lines >= 1 and #input.lines <= 50, "invalid lines")

local lines = json.array()
local seen = {}

for i = 1, #input.lines do
  local line = input.lines[i]
  assert(type(line) == "table", "invalid line")
  assert(type(line.sku) == "string" and #line.sku > 0, "invalid sku")
  assert(not seen[line.sku], "duplicate sku")
  seen[line.sku] = true
  assert(type(line.qty) == "number" and line.qty == math.floor(line.qty) and line.qty >= 1 and line.qty <= 1000, "invalid quantity")
  lines[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})

if #existing > 0 then
  assert(existing[1].payload == payload, "conflicting batch")
  rover.result({status = "replayed"})
  return
end

for i = 1, #lines do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {lines[i].sku})
  assert(#rows > 0, "unknown sku")
  assert(rows[1].available >= lines[i].qty, "insufficient stock")
end

local statements = json.array()
for i = 1, #lines do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {lines[i].qty, lines[i].sku}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
