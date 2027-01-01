local input = rover.input()

local function fail(message)
  error(message, 0)
end

if type(input) ~= "table"
  or type(input.batch) ~= "string"
  or input.batch == ""
  or type(input.lines) ~= "table"
  or #input.lines < 1
  or #input.lines > 50 then
  fail("invalid input")
end

local seen = {}
local lines = json.array()

for i = 1, #input.lines do
  local line = input.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or seen[line.sku]
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000 then
    fail("invalid line")
  end
  seen[line.sku] = true
  lines[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local batches = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})

if #batches > 0 then
  if batches[1].payload ~= payload then
    fail("batch ID conflict")
  end
  rover.result({status = "replayed"})
  return
end

local updates = {}
for i = 1, #lines do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {lines[i].sku})
  if #rows == 0 then
    fail("unknown SKU")
  end
  if rows[1].available < lines[i].qty then
    fail("insufficient stock")
  end
  updates[i] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {lines[i].qty, lines[i].sku}
  }
end

updates[#updates + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

sqlite.transaction("warehouse.db", updates)
rover.result({status = "applied"})
