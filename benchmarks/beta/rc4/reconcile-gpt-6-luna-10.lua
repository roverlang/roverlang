local function fail()
  error("invalid input")
end

local function read_rows(file)
  local ok, text = pcall(fs.read, path.join({"input", file}))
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

    local normalized = amount:gsub("^0+", "")
    if normalized == "" then normalized = "0" end
    if #normalized > 10 or (#normalized == 10 and normalized > "1000000000") then
      fail()
    end

    values[i - 1] = {id = id, cents = tonumber(normalized)}
  end

  return values
end

local ok, result = pcall(function()
  local invoices = read_rows("invoices.csv")
  local payments = read_rows("payments.csv")

  local invoice_by_id, payment_totals = {}, {}
  for _, row in ipairs(invoices) do
    if invoice_by_id[row.id] ~= nil then fail() end
    invoice_by_id[row.id] = row.cents
  end

  for _, row in ipairs(payments) do
    payment_totals[row.id] = (payment_totals[row.id] or 0) + row.cents
  end

  local ids, seen = {}, {}
  for id in pairs(invoice_by_id) do
    ids[#ids + 1] = id
    seen[id] = true
  end
  for id in pairs(payment_totals) do
    if not seen[id] then ids[#ids + 1] = id end
  end
  table.sort(ids)

  local exceptions, matched = json.array(), 0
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

  return {matched = matched, exceptions = exceptions}
end)

if not ok then fail() end
rover.result(result)
