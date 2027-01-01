local request = rover.input()

if type(request) ~= "table"
  or type(request.budget_ms) ~= "number"
  or request.budget_ms % 1 ~= 0
  or request.budget_ms < 0
  or request.budget_ms > 1000000 then
  error("invalid input")
end

local ok, content = pcall(fs.read, "input/timings.csv")
if not ok then
  error("unable to read timings")
end

local decoded, rows = pcall(csv.decode, content)
if not decoded or type(rows) ~= "table" or #rows == 0 then
  error("invalid timings CSV")
end

if #rows[1] ~= 2 or rows[1][1] ~= "service" or rows[1][2] ~= "ms" then
  error("invalid timings header")
end

if #rows - 1 > 500 then
  error("too many timing records")
end

local samples = {}
for i = 2, #rows do
  local row = rows[i]
  if #row ~= 2 or type(row[1]) ~= "string" or row[1] == ""
    or type(row[2]) ~= "string" or not row[2]:match("^%d+$") then
    error("invalid timing record")
  end

  local ms = tonumber(row[2])
  if not ms or ms > 1000000 then
    error("invalid timing value")
  end

  local service = row[1]
  if not samples[service] then
    samples[service] = {}
  end
  samples[service][#samples[service] + 1] = ms
end

local slow = json.array()
local services = {}
for service in pairs(samples) do
  services[#services + 1] = service
end
table.sort(services)

for _, service in ipairs(services) do
  local values = samples[service]
  table.sort(values)
  local rank = math.floor((95 * #values + 99) / 100)
  local p95 = values[rank]
  if p95 > request.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = #rows - 1})
