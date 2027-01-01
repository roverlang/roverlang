local function fail()
  error("invalid invoice or payment data", 0)
end

local function parse_amount(value)
  if type(value) ~= "string" or not value:match("^%d+$") then
    fail()
  end
  local amount = tonumber(value)
  if not amount or amount > 1000000000 then
    fail()
  end
  return amount
end

local function read_rows(path)
  local ok, content = pcall(fs.read, path)
  if not ok then
    fail()
  end

  local parsed, rows = pcall(csv.decode, content)
  if not parsed or type(rows) ~= "table" or #rows == 0 then
    fail()
  end
  if #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    fail()
  end
  if #rows - 1 > 1000 then
    fail()
  end

  local records = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then
      fail()
    end
    records[#records + 1] = {id = row[1], cents = parse_amount(row[2])}
  end
  return records
end

local invoices = {}
for _, row in ipairs(read_rows("input/invoices.csv")) do
  if invoices[row.id] ~= nil then
    fail()
  end
  invoices[row.id] = row.cents
end

local payments = {}
for _, row in ipairs(read_rows("input/payments.csv")) do
  payments[row.id] = (payments[row.id] or 0) + row.cents
end

local ids = {}
local seen = {}
for id in pairs(invoices) do
  seen[id] = true
  ids[#ids + 1] = id
end
for id in pairs(payments) do
  if not seen[id] then
    ids[#ids + 1] = id
  end
end
table.sort(ids)

local matched = 0
local exceptions = json.array()
for _, id in ipairs(ids) do
  local invoice = invoices[id]
  local payment = payments[id]
  if invoice ~= nil and payment ~= nil and invoice == payment then
    matched = matched + 1
  else
    local kind
    if invoice == nil then
      kind = "orphan"
    elseif payment == nil then
      kind = "unpaid"
    else
      kind = "balance"
    end
    exceptions[#exceptions + 1] = {
      id = id,
      kind = kind,
      delta = (invoice or 0) - (payment or 0)
    }
  end
end

rover.result({matched = matched, exceptions = exceptions})
