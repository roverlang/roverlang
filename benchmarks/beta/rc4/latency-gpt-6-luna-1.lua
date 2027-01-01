local request = rover.input()

if type(request) ~= "table"
  or type(request.budget_ms) ~= "number"
  or request.budget_ms ~= math.floor(request.budget_ms)
  or request.budget_ms < 0
  or request.budget_ms > 1000000 then
  error("invalid budget")
end

local ok, rows = pcall(csv.decode, fs.read("input/timings.csv"))
if not ok or type(rows) ~= "table" or #rows < 1 or #rows > 501 then
  error("invalid CSV")
end

local header = rows[1]
if type(header) ~= "table" or #header ~= 2 or header[1] ~= "service" or header[2] ~= "ms" then
  error("invalid header")
end

local values = {}
for i = 2, #rows do
  local row = rows[i]
  if type(row) ~= "table" or #row ~= 2 then
    error("invalid row")
  end

  local service, ms = row[1], row[2]
  if type(service) ~= "string" or service == ""
    or type(ms) ~= "string" or not ms:match("^%d+$") then
    error("invalid row")
  end

  local number = tonumber(ms)
  if not number or number > 1000000 then
    error("invalid row")
  end

  if values[service] == nil then
    values[service] = {}
  end
  values[service][#values[service] + 1] = number
end

local services = {}
for service in pairs(values) do
  services[#services + 1] = service
end
table.sort(services)

local slow = json.array()
for _, service in ipairs(services) do
  local samples = values[service]
  table.sort(samples)
  local rank = math.ceil(95 * #samples / 100)
  local p95 = samples[rank]
  if p95 > request.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = #rows - 1})
