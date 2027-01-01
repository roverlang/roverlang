local request = rover.input()

if type(request) ~= "table"
  or type(request.budget_ms) ~= "number"
  or request.budget_ms % 1 ~= 0
  or request.budget_ms < 0
  or request.budget_ms > 1000000 then
  error("invalid budget")
end

local rows = csv.decode(fs.read(path.join({"input", "timings.csv"})))
if #rows == 0 or #rows > 501
  or #rows[1] ~= 2
  or rows[1][1] ~= "service"
  or rows[1][2] ~= "ms" then
  error("invalid CSV header")
end

local values = {}
for i = 2, #rows do
  local row = rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    error("invalid CSV record")
  end

  local ms = tonumber(row[2])
  if not ms or ms > 1000000 then
    error("invalid latency")
  end

  local service = row[1]
  if not values[service] then
    values[service] = {}
  end
  values[service][#values[service] + 1] = ms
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
