local input = rover.input()

if type(input) ~= "table" or type(input.batch) ~= "string" or input.batch == "" then
  error("invalid batch")
end

if type(input.lines) ~= "table" then
  error("invalid lines")
end

local count = #input.lines
if count < 1 or count > 50 then
  error("invalid lines")
end

local seen = {}
local lines = json.array()

for i = 1, count do
  local line = input.lines[i]
  if type(line) ~= "table" or type(line.sku) ~= "string" or line.sku == "" then
    error("invalid line")
  end

  for key in pairs(line) do
    if key ~= "sku" and key ~= "qty" then
      error("invalid line")
    end
  end

  local qty = line.qty
  if type(qty) ~= "number" or qty % 1 ~= 0 or qty < 1 or qty > 1000 then
    error("invalid quantity")
  end

  if seen[line.sku] then
    error("duplicate SKU")
  end
  seen[line.sku] = true
  lines[i] = {sku = line.sku, qty = qty}
end

for key in pairs(input.lines) do
  if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
    error("invalid lines")
  end
end

local payload = json.encode(lines)
local existing = sqlite.query(
  "warehouse.db",
  "SELECT payload FROM batches WHERE id = ?",
  {input.batch}
)

if #existing > 0 then
  if existing[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  error("batch ID conflict")
end

local statements = json.array()

for i = 1, count do
  local line = lines[i]
  local rows = sqlite.query(
    "warehouse.db",
    "SELECT available FROM stock WHERE sku = ?",
    {line.sku}
  )

  if #rows == 0 then
    error("unknown SKU")
  end
  if rows[1].available < line.qty then
    error("insufficient stock")
  end

  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {line.qty, line.sku}
  }
end

statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
