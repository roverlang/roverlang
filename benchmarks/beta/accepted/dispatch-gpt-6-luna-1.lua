local input = rover.input()

if type(input) ~= "table"
   or type(input.batch) ~= "string"
   or input.batch == ""
   or type(input.lines) ~= "table"
   or #input.lines < 1
   or #input.lines > 50 then
  error("invalid input")
end

local seen = {}
local normalized = json.array()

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
    error("invalid input")
  end
  seen[line.sku] = true
  normalized[i] = { sku = line.sku, qty = line.qty }
end

local payload = json.encode(normalized)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", { input.batch })

if #existing > 0 then
  if existing[1].payload ~= payload then
    error("batch ID conflict")
  end
  rover.result({ status = "replayed" })
  return
end

local stock = {}
for i = 1, #normalized do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", { normalized[i].sku })
  if #rows == 0 then
    error("unknown SKU")
  end
  if #rows ~= 1 then
    error("invalid stock data")
  end
  stock[i] = rows[1].available
  if type(stock[i]) ~= "number" or stock[i] < normalized[i].qty then
    error("insufficient stock")
  end
end

local statements = json.array()
for i = 1, #normalized do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = { normalized[i].qty, normalized[i].sku, normalized[i].qty }
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = { input.batch, payload }
}

local changes = sqlite.transaction("warehouse.db", statements)
if #changes ~= #statements then
  error("database operation failed")
end
for i = 1, #normalized do
  if changes[i] ~= 1 then
    error("database operation failed")
  end
end
if changes[#statements] ~= 1 then
  error("database operation failed")
end

rover.result({ status = "applied" })
