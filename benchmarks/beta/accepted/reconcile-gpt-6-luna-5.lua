local input = rover.input()

local function fail()
  error("invalid invoice or payment data")
end

local function read_rows(path)
  local ok, text = pcall(fs.read, path)
  if not ok then fail() end
  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows < 1 then fail() end
  if #rows > 1001 then fail() end
  if type(rows[1]) ~= "table" or #rows[1] ~= 2
      or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    fail()
  end
  return rows
end

local function parse_amount(value)
  if type(value) ~= "string" or not value:match("^%d+$") then fail() end
  local n = tonumber(value)
  if not n or n > 1000000000 then fail() end
  return n
end

local invoice_rows = read_rows("input/invoices.csv")
local payment_rows = read_rows("input/payments.csv")

local invoices, payments = {}, {}

for i = 2, #invoice_rows do
  local row = invoice_rows[i]
  if type(row) ~= "table" or #row ~= 2 then fail() end
  local id = row[1]
  if type(id) ~= "string" or id == "" or invoices[id] ~= nil then fail() end
  invoices[id] = parse_amount(row[2])
end

for i = 2, #payment_rows do
  local row = payment_rows[i]
  if type(row) ~= "table" or #row ~= 2 then fail() end
  local id = row[1]
  if type(id) ~= "string" or id == "" then fail() end
  local amount = parse_amount(row[2])
  payments[id] = (payments[id] or 0) + amount
end

local ids, seen = {}, {}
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
    local kind, delta
    if invoice == nil then
      kind, delta = "orphan", -(payment or 0)
    elseif payment == nil then
      kind, delta = "unpaid", invoice
    else
      kind, delta = "balance", invoice - payment
    end
    exceptions[#exceptions + 1] = { id = id, kind = kind, delta = delta }
  end
end

rover.result({ matched = matched, exceptions = exceptions })
