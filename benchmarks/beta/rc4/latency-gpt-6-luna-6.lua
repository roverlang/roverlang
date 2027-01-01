local request = rover.input()

if type(request) ~= "table"
  or type(request.budget_ms) ~= "number"
  or request.budget_ms % 1 ~= 0
  or request.budget_ms < 0
  or request.budget_ms > 1000000 then
  error("invalid input")
end

local rows = csv.decode(fs.read("input/timings.csv"))
if #rows == 0 or #rows[1] ~= 2
  or rows[1][1] ~= "service" or rows[1][2] ~= "ms"
  or #rows - 1 > 500 then
  error("invalid CSV")
end

local samples = #rows - 1
local by_service = {}

for i = 2, #rows do
  local row = rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    error("invalid CSV record")
  end

  local ms = tonumber(row[2])
  if not ms or ms > 1000000 then
    error("invalid latency")
  end

  local values = by_service[row[1]]
  if not values then
    values = {}
    by_service[row[1]] = values
  end
  values[#values + 1] = ms
end

local slow = json.array()
local services = {}
for service in pairs(by_service) do
  services[#services + 1] = service
end
table.sort(services)

for _, service in ipairs(services) do
  local values = by_service[service]
  table.sort(values)
  local rank = math.ceil(95 * #values / 100)
  local p95 = values[rank]
  if p95 > request.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = samples})
