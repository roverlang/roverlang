local function fail()
  error("invalid invoice or payment data")
end

local function read_rows(file)
  local ok, text = pcall(fs.read, file)
  if not ok then fail() end
  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows < 1 or #rows > 1001 then fail() end
  if type(rows[1]) ~= "table" or #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then fail() end
  return rows
end

local function parse_amount(value)
  if type(value) ~= "string" or not value:match("^%d+$") then fail() end
  local amount = tonumber(value)
  if not amount or amount > 1000000000 then fail() end
  return amount
end

local invoices = {}
local invoice_rows = read_rows("input/invoices.csv")
for i = 2, #invoice_rows do
  local row = invoice_rows[i]
  if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then fail() end
  if invoices[row[1]] ~= nil then fail() end
  invoices[row[1]] = parse_amount(row[2])
end

local payments = {}
local payment_rows = read_rows("input/payments.csv")
for i = 2, #payment_rows do
  local row = payment_rows[i]
  if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then fail() end
  local amount = parse_amount(row[2])
  payments[row[1]] = (payments[row[1]] or 0) + amount
end

local ids = {}
local seen = {}
for id in pairs(invoices) do
  ids[#ids + 1] = id
  seen[id] = true
end
for id in pairs(payments) do
  if not seen[id] then ids[#ids + 1] = id end
end
table.sort(ids)

local exceptions = json.array()
local matched = 0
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
