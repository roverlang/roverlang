local function fail()
  error("invalid invoice or payment data", 0)
end

local function read_rows(path)
  local ok, content = pcall(fs.read, path)
  if not ok or type(content) ~= "string" then fail() end

  local parsed, rows = pcall(csv.decode, content)
  if not parsed or type(rows) ~= "table" or #rows < 1 or #rows > 1001 then
    fail()
  end

  local header = rows[1]
  if type(header) ~= "table" or #header ~= 2 or header[1] ~= "id" or header[2] ~= "cents" then
    fail()
  end

  local data = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end

    local id, amount = row[1], row[2]
    if type(id) ~= "string" or id == "" or type(amount) ~= "string"
      or not regex.is_match("^[0-9]+$", amount) then
      fail()
    end

    local significant = amount:gsub("^0+", "")
    if significant == "" then significant = "0" end
    if #significant > 10 or (#significant == 10 and significant > "1000000000") then
      fail()
    end
    data[#data + 1] = {id, tonumber(significant)}
  end
  return data
end

local invoices = read_rows("input/invoices.csv")
local payments = read_rows("input/payments.csv")

local invoice_totals, payment_totals = {}, {}
for _, row in ipairs(invoices) do
  local id = row[1]
  if invoice_totals[id] ~= nil then fail() end
  invoice_totals[id] = row[2]
end
for _, row in ipairs(payments) do
  local id, amount = row[1], row[2]
  payment_totals[id] = (payment_totals[id] or 0) + amount
end

local ids, seen = {}, {}
for id in pairs(invoice_totals) do
  ids[#ids + 1] = id
  seen[id] = true
end
for id in pairs(payment_totals) do
  if not seen[id] then ids[#ids + 1] = id end
end
table.sort(ids, function(a, b) return a < b end)

local matched, exceptions = 0, json.array()
for _, id in ipairs(ids) do
  local invoice, payment = invoice_totals[id], payment_totals[id]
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
