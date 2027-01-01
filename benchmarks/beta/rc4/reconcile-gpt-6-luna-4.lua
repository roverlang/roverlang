local invoices = csv.decode(fs.read("input/invoices.csv"))
local payments = csv.decode(fs.read("input/payments.csv"))

local function validate_header(rows)
  assert(#rows >= 1, "invalid CSV")
  assert(#rows[1] == 2 and rows[1][1] == "id" and rows[1][2] == "cents", "invalid header")
  assert(#rows - 1 <= 1000, "too many rows")
end

validate_header(invoices)
validate_header(payments)

local invoice_totals = {}
local payment_totals = {}
local ids = {}

local function parse_amount(text)
  assert(text:match("^%d+$"), "invalid amount")
  local amount = tonumber(text)
  assert(amount and amount <= 1000000000, "invalid amount")
  return amount
end

for i = 2, #invoices do
  local row = invoices[i]
  assert(#row == 2 and row[1] ~= "", "invalid invoice row")
  local id = row[1]
  assert(invoice_totals[id] == nil, "duplicate invoice")
  invoice_totals[id] = parse_amount(row[2])
  ids[id] = true
end

for i = 2, #payments do
  local row = payments[i]
  assert(#row == 2 and row[1] ~= "", "invalid payment row")
  local id = row[1]
  payment_totals[id] = (payment_totals[id] or 0) + parse_amount(row[2])
  ids[id] = true
end

local ordered_ids = {}
for id in pairs(ids) do
  ordered_ids[#ordered_ids + 1] = id
end
table.sort(ordered_ids)

local exceptions = json.array()
local matched = 0

for _, id in ipairs(ordered_ids) do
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
