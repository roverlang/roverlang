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
for i, line in ipairs(input.lines) do
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000
    or seen[line.sku] then
    error("invalid line")
  end
  seen[line.sku] = true
end

local payload = json.encode(input.lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})
if #existing > 0 then
  if existing[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  error("conflicting batch")
end

local placeholders = {}
local params = {}
for i, line in ipairs(input.lines) do
  placeholders[i] = "?"
  params[i] = line.sku
end

local rows = sqlite.query(
  "warehouse.db",
  "SELECT sku, available FROM stock WHERE sku IN (" .. table.concat(placeholders, ",") .. ")",
  params
)

local stock = {}
for _, row in ipairs(rows) do
  stock[row.sku] = row.available
end

for _, line in ipairs(input.lines) do
  local available = stock[line.sku]
  if available == nil then
    error("unknown item")
  end
  if available < line.qty then
    error("insufficient stock")
  end
end

local statements = json.array()
for _, line in ipairs(input.lines) do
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
