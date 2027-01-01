local input = rover.input()

if type(input) ~= "table"
  or type(input.budget_ms) ~= "number"
  or input.budget_ms < 0
  or input.budget_ms > 1000000
  or input.budget_ms ~= math.floor(input.budget_ms) then
  error("invalid input")
end

local rows = csv.decode(fs.read("input/timings.csv"))
if #rows == 0 or #rows[1] ~= 2
  or rows[1][1] ~= "service" or rows[1][2] ~= "ms"
  or #rows - 1 > 500 then
  error("invalid CSV")
end

local samples = 0
local values_by_service = {}

for i = 2, #rows do
  local row = rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    error("invalid CSV record")
  end

  local ms = tonumber(row[2])
  if not ms or ms > 1000000 then
    error("invalid milliseconds")
  end

  local values = values_by_service[row[1]]
  if not values then
    values = {}
    values_by_service[row[1]] = values
  end
  values[#values + 1] = ms
  samples = samples + 1
end

local services = {}
for service in pairs(values_by_service) do
  services[#services + 1] = service
end
table.sort(services)

local slow = json.array()
for _, service in ipairs(services) do
  local values = values_by_service[service]
  table.sort(values)
  local rank = math.ceil(95 * #values / 100)
  local p95 = values[rank]
  if p95 > input.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = samples})
