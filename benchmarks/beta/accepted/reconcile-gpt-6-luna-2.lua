local function fail()
  error("invalid invoice or payment data")
end

local function parse_file(path)
  local ok, text = pcall(fs.read, path)
  if not ok then fail() end

  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows < 1 or #rows > 1001 then
    fail()
  end

  if type(rows[1]) ~= "table" or #rows[1] ~= 2
      or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    fail()
  end

  local values = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end

    local id, amount = row[1], row[2]
    if type(id) ~= "string" or id == "" or type(amount) ~= "string"
        or not amount:match("^%d+$") then
      fail()
    end

    local n = tonumber(amount)
    if not n or n > 1000000000 then fail() end
    values[#values + 1] = { id = id, cents = n }
  end

  return values
end

local invoice_rows = parse_file("input/invoices.csv")
local payment_rows = parse_file("input/payments.csv")

local invoices, payments = {}, {}
for _, row in ipairs(invoice_rows) do
  if invoices[row.id] ~= nil then fail() end
  invoices[row.id] = row.cents
end
for _, row in ipairs(payment_rows) do
  payments[row.id] = (payments[row.id] or 0) + row.cents
end

local ids = {}
for id in pairs(invoices) do ids[id] = true end
for id in pairs(payments) do ids[id] = true end

local ordered_ids = {}
for id in pairs(ids) do ordered_ids[#ordered_ids + 1] = id end
table.sort(ordered_ids)

local matched = 0
local exceptions = json.array()

for _, id in ipairs(ordered_ids) do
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

rover.result({ matched = matched, exceptions = exceptions })
