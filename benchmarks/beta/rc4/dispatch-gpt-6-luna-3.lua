local request = rover.input()

assert(type(request) == "table", "invalid input")
assert(type(request.batch) == "string" and #request.batch > 0, "invalid batch")
assert(type(request.lines) == "table", "invalid lines")

local count = #request.lines
assert(count >= 1 and count <= 50, "invalid lines")

local seen = {}
for i = 1, count do
  local line = request.lines[i]
  assert(type(line) == "table", "invalid line")
  assert(type(line.sku) == "string" and #line.sku > 0, "invalid sku")
  assert(not seen[line.sku], "duplicate sku")
  seen[line.sku] = true
  assert(type(line.qty) == "number" and line.qty > 0 and line.qty <= 1000 and line.qty % 1 == 0, "invalid quantity")
end

local payload = json.encode(request.lines)
local prior = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {request.batch})
if #prior > 0 then
  assert(prior[1].payload == payload, "conflicting batch")
  rover.result({status = "replayed"})
  return
end

for i = 1, count do
  local line = request.lines[i]
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {line.sku})
  assert(#rows == 1, "unknown sku")
  assert(rows[1].available >= line.qty, "insufficient stock")
end

local statements = {}
for i = 1, count do
  local line = request.lines[i]
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {line.qty, line.sku}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
