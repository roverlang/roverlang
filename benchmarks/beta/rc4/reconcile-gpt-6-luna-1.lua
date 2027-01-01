local invoices = csv.decode(fs.read("input/invoices.csv"))
local payments = csv.decode(fs.read("input/payments.csv"))

assert(#invoices > 0 and #payments > 0, "missing header")
assert(#invoices[1] == 2 and invoices[1][1] == "id" and invoices[1][2] == "cents", "invalid invoice header")
assert(#payments[1] == 2 and payments[1][1] == "id" and payments[1][2] == "cents", "invalid payment header")
assert(#invoices - 1 <= 1000 and #payments - 1 <= 1000, "too many rows")

local invoice_totals = {}
local payment_totals = {}
local all_ids = {}

local function amount(text)
  assert(type(text) == "string" and text:match("^%d+$"), "invalid amount")
  local value = tonumber(text)
  assert(value and value <= 1000000000, "invalid amount")
  return value
end

for i = 2, #invoices do
  local row = invoices[i]
  assert(#row == 2 and row[1] ~= "", "invalid invoice row")
  assert(invoice_totals[row[1]] == nil, "duplicate invoice")
  invoice_totals[row[1]] = amount(row[2])
  all_ids[row[1]] = true
end

for i = 2, #payments do
  local row = payments[i]
  assert(#row == 2 and row[1] ~= "", "invalid payment row")
  payment_totals[row[1]] = (payment_totals[row[1]] or 0) + amount(row[2])
  all_ids[row[1]] = true
end

local ids = {}
for id in pairs(all_ids) do
  ids[#ids + 1] = id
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

rover.result({matched = matched, exceptions = exceptions})
