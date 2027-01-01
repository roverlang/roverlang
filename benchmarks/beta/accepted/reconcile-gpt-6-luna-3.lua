local invoices_csv = fs.read("input/invoices.csv")
local payments_csv = fs.read("input/payments.csv")

local function parse_file(text)
  local rows = csv.decode(text)
  if #rows == 0 or #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    error("invalid header")
  end
  if #rows > 1001 then error("too many rows") end

  local entries = {}
  for i = 2, #rows do
    local row = rows[i]
    if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
      error("invalid row")
    end
    if #row[2] > 10 or (#row[2] == 10 and row[2] > "1000000000") then
      error("invalid amount")
    end
    entries[#entries + 1] = { id = row[1], cents = tonumber(row[2]) }
  end
  return entries
end

local invoices = parse_file(invoices_csv)
local payments = parse_file(payments_csv)
local invoice_totals, payment_totals = {}, {}

for _, entry in ipairs(invoices) do
  if invoice_totals[entry.id] ~= nil then error("duplicate invoice") end
  invoice_totals[entry.id] = entry.cents
end

for _, entry in ipairs(payments) do
  payment_totals[entry.id] = (payment_totals[entry.id] or 0) + entry.cents
end

local ids, seen = {}, {}
for id in pairs(invoice_totals) do
  ids[#ids + 1] = id
  seen[id] = true
end
for id in pairs(payment_totals) do
  if not seen[id] then ids[#ids + 1] = id end
end
table.sort(ids)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ids) do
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

rover.result({ matched = matched, exceptions = exceptions })
