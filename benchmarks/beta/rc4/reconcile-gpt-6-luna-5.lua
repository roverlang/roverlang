local function fail()
  error("invalid input", 0)
end

local function read_rows(path)
  local ok, content = pcall(fs.read, path)
  if not ok then
    fail()
  end

  local parsed, rows = pcall(csv.decode, content)
  if not parsed or type(rows) ~= "table" or #rows < 1 then
    fail()
  end

  local header = rows[1]
  if type(header) ~= "table" or #header ~= 2 or header[1] ~= "id" or header[2] ~= "cents" then
    fail()
  end

  if #rows - 1 > 1000 then
    fail()
  end

  local records = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then
      fail()
    end

    local id = row[1]
    local amount = row[2]
    if type(id) ~= "string" or id == "" or type(amount) ~= "string"
      or not amount:match("^%d+$") then
      fail()
    end

    local cents = tonumber(amount)
    if not cents or cents > 1000000000 then
      fail()
    end
    records[#records + 1] = {id = id, cents = cents}
  end

  return records
end

local invoices = read_rows("input/invoices.csv")
local payments = read_rows("input/payments.csv")
local invoice_by_id = {}
local payment_totals = {}
local all_ids = {}

for _, row in ipairs(invoices) do
  if invoice_by_id[row.id] ~= nil then
    fail()
  end
  invoice_by_id[row.id] = row.cents
  all_ids[row.id] = true
end

for _, row in ipairs(payments) do
  payment_totals[row.id] = (payment_totals[row.id] or 0) + row.cents
  all_ids[row.id] = true
end

local ids = {}
for id in pairs(all_ids) do
  ids[#ids + 1] = id
end
table.sort(ids)

local matched = 0
local exceptions = json.array()

for _, id in ipairs(ids) do
  local invoice = invoice_by_id[id]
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
