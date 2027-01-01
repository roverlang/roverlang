local input = rover.input()

local function fail()
  error("invalid input or dispatch failure")
end

if type(input) ~= "table"
  or type(input.batch) ~= "string"
  or input.batch == ""
  or type(input.lines) ~= "table"
  or #input.lines < 1
  or #input.lines > 50 then
  fail()
end

local seen = {}
local normalized = json.array()

for i = 1, #input.lines do
  local line = input.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000
    or seen[line.sku] then
    fail()
  end
  seen[line.sku] = true
  normalized[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(normalized)
local prior = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})

if #prior > 0 then
  if prior[1].payload ~= payload then fail() end
  rover.result({status = "replayed"})
  return
end

for i = 1, #normalized do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {normalized[i].sku})
  if #rows ~= 1 or type(rows[1].available) ~= "number" or rows[1].available < normalized[i].qty then
    fail()
  end
end

local statements = json.array()
for i = 1, #normalized do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {normalized[i].qty, normalized[i].sku, normalized[i].qty}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

local changes = sqlite.transaction("warehouse.db", statements)
for i = 1, #normalized do
  if changes[i] ~= 1 then fail() end
end
if changes[#statements] ~= 1 then fail() end

rover.result({status = "applied"})
