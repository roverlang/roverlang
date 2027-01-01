local request = rover.input()
if type(request) ~= "table" or type(request.budget_ms) ~= "number"
  or request.budget_ms ~= math.floor(request.budget_ms)
  or request.budget_ms < 0 or request.budget_ms > 1000000 then
  error("invalid budget")
end

local rows = csv.decode(fs.read("input/timings.csv"))
if #rows < 1 or #rows > 501 or #rows[1] ~= 2
  or rows[1][1] ~= "service" or rows[1][2] ~= "ms" then
  error("invalid CSV header")
end

local samples = #rows - 1
local values = {}
for i = 2, #rows do
  local row = rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    error("invalid CSV row")
  end
  local ms = tonumber(row[2])
  if not ms or ms > 1000000 then
    error("invalid latency")
  end
  local service = row[1]
  if values[service] == nil then values[service] = {} end
  values[service][#values[service] + 1] = ms
end

local services = {}
for service in pairs(values) do
  services[#services + 1] = service
end
table.sort(services)

local slow = json.array()
for _, service in ipairs(services) do
  local latencies = values[service]
  table.sort(latencies)
  local rank = math.floor((95 * #latencies + 99) / 100)
  local p95 = latencies[rank]
  if p95 > request.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = samples})
