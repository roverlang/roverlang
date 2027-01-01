local request = rover.input()

local function fail()
  error("invalid request")
end

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table"
  or #request.lines < 1
  or #request.lines > 50 then
  fail()
end

local seen = {}
local normalized = json.array()

for i = 1, #request.lines do
  local line = request.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or seen[line.sku]
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000 then
    fail()
  end
  seen[line.sku] = true
  normalized[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(normalized)
local prior = sqlite.query(
  "warehouse.db",
  "SELECT payload FROM batches WHERE id = ?",
  {request.batch}
)

if #prior > 0 then
  if prior[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  fail()
end

local statements = {}
for i = 1, #normalized do
  local line = normalized[i]
  local rows = sqlite.query(
    "warehouse.db",
    "SELECT available FROM stock WHERE sku = ?",
    {line.sku}
  )
  if #rows ~= 1 or type(rows[1].available) ~= "number"
    or rows[1].available < line.qty then
    fail()
  end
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
