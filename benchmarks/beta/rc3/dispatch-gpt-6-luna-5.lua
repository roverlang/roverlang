local request = rover.input()

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table"
  or #request.lines < 1
  or #request.lines > 50 then
  error("invalid input")
end

local seen = {}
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
    error("invalid input")
  end
  seen[line.sku] = true
end

local payload = json.encode(request.lines)
local db = "warehouse.db"
local prior = sqlite.query(db, "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #prior > 0 then
  if prior[1].payload ~= payload then
    error("batch ID conflict")
  end
  rover.result({status = "replayed"})
  return
end

for i = 1, #request.lines do
  local line = request.lines[i]
  local rows = sqlite.query(db, "SELECT available FROM stock WHERE sku = ?", {line.sku})
  if #rows == 0 then
    error("unknown SKU")
  end
  if type(rows[1].available) ~= "number" or rows[1].available < line.qty then
    error("insufficient stock")
  end
end

local statements = json.array()
for i = 1, #request.lines do
  local line = request.lines[i]
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {line.qty, line.sku, line.qty}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

local ok, counts = pcall(sqlite.transaction, db, statements)
if not ok then
  error("dispatch failed")
end
for i = 1, #request.lines do
  if counts[i] ~= 1 then
    error("dispatch failed")
  end
end

rover.result({status = "applied"})
