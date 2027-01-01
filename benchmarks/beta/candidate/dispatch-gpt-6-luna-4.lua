local input = rover.input()

if type(input) ~= "table" or type(input.batch) ~= "string" or input.batch == "" then
  error("invalid batch")
end
if type(input.lines) ~= "table" or #input.lines < 1 or #input.lines > 50 then
  error("invalid lines")
end

local seen = {}
local lines = json.array()

for i = 1, #input.lines do
  local line = input.lines[i]
  if type(line) ~= "table" or type(line.sku) ~= "string" or line.sku == "" then
    error("invalid line")
  end
  if seen[line.sku] then
    error("duplicate SKU")
  end
  if type(line.qty) ~= "number" or line.qty < 1 or line.qty > 1000 or line.qty % 1 ~= 0 then
    error("invalid quantity")
  end
  seen[line.sku] = true
  lines[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})

if #existing > 0 then
  if existing[1].payload ~= payload then
    error("batch ID conflict")
  end
  rover.result({status = "replayed"})
  return
end

for i = 1, #lines do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {lines[i].sku})
  if #rows == 0 then
    error("unknown SKU")
  end
  if rows[1].available < lines[i].qty then
    error("insufficient stock")
  end
end

local statements = json.array()
for i = 1, #lines do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {lines[i].qty, lines[i].sku, lines[i].qty}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
