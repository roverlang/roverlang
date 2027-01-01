local function fail()
  error("invalid invoice or payment data")
end

local function valid_cents(s)
  if type(s) ~= "string" or #s == 0 then
    return nil
  end
  for i = 1, #s do
    local b = s:byte(i)
    if b < 48 or b > 57 then
      return nil
    end
  end
  local normalized = s:gsub("^0+", "")
  if normalized == "" then
    normalized = "0"
  end
  if #normalized > 10 or (#normalized == 10 and normalized > "1000000000") then
    return nil
  end
  return tonumber(normalized)
end

local function read_rows(path)
  local ok, text = pcall(fs.read, path)
  if not ok then
    fail()
  end
  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows == 0 then
    fail()
  end
  local header = rows[1]
  if type(header) ~= "table" or #header ~= 2 or header[1] ~= "id" or header[2] ~= "cents" then
    fail()
  end
  if #rows - 1 > 1000 then
    fail()
  end
  return rows
end

local invoices = {}
local payments = {}

local invoice_rows = read_rows("input/invoices.csv")
for i = 2, #invoice_rows do
  local row = invoice_rows[i]
  if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then
    fail()
  end
  local amount = valid_cents(row[2])
  if amount == nil or invoices[row[1]] ~= nil then
    fail()
  end
  invoices[row[1]] = amount
end

local payment_rows = read_rows("input/payments.csv")
for i = 2, #payment_rows do
  local row = payment_rows[i]
  if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then
    fail()
  end
  local amount = valid_cents(row[2])
  if amount == nil then
    fail()
  end
  payments[row[1]] = (payments[row[1]] or 0) + amount
end

local ids = {}
local seen = {}
for id in pairs(invoices) do
  ids[#ids + 1] = id
  seen[id] = true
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
    local delta = (invoice or 0) - (payment or 0)
    local kind
    if invoice == nil then
      kind = "orphan"
    elseif payment == nil then
      kind = "unpaid"
    else
      kind = "balance"
    end
    exceptions[#exceptions + 1] = {id = id, kind = kind, delta = delta}
  end
end

rover.result({matched = matched, exceptions = exceptions})
