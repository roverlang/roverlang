local invoices_csv = fs.read("input/invoices.csv")
local payments_csv = fs.read("input/payments.csv")

local function parse(text)
  local ok, rows = pcall(csv.decode, text)
  if not ok or type(rows) ~= "table" or #rows < 1 then
    error("invalid CSV")
  end
  if #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    error("invalid header")
  end
  if #rows - 1 > 1000 then
    error("too many rows")
  end

  local entries = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 or type(row[1]) ~= "string"
      or row[1] == "" or type(row[2]) ~= "string"
      or not row[2]:match("^%d+$") then
      error("invalid row")
    end
    local amount = tonumber(row[2])
    if not amount or amount > 1000000000 then
      error("invalid amount")
    end
    entries[#entries + 1] = {id = row[1], cents = amount}
  end
  return entries
end

local invoice_rows = parse(invoices_csv)
local payment_rows = parse(payments_csv)
local invoice_totals = {}
local payment_totals = {}

for _, entry in ipairs(invoice_rows) do
  if invoice_totals[entry.id] ~= nil then
    error("duplicate invoice")
  end
  invoice_totals[entry.id] = entry.cents
end

for _, entry in ipairs(payment_rows) do
  payment_totals[entry.id] = (payment_totals[entry.id] or 0) + entry.cents
end

local ids = {}
for id in pairs(invoice_totals) do
  ids[id] = true
end
for id in pairs(payment_totals) do
  ids[id] = true
end

local sorted_ids = {}
for id in pairs(ids) do
  sorted_ids[#sorted_ids + 1] = id
end
table.sort(sorted_ids)

local exceptions = json.array()
local matched = 0

for _, id in ipairs(sorted_ids) do
  local invoice = invoice_totals[id]
  local payment = payment_totals[id]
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
