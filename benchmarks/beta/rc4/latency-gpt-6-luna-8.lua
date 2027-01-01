local request = rover.input()

if type(request) ~= "table"
   or type(request.budget_ms) ~= "number"
   or request.budget_ms ~= math.floor(request.budget_ms)
   or request.budget_ms < 0
   or request.budget_ms > 1000000 then
  error("invalid budget")
end

local ok, rows = pcall(csv.decode, fs.read("input/timings.csv"))
if not ok or type(rows) ~= "table" or #rows == 0 then
  error("invalid CSV")
end

if type(rows[1]) ~= "table" or #rows[1] ~= 2
   or rows[1][1] ~= "service" or rows[1][2] ~= "ms" then
  error("invalid header")
end

local values = {}
local samples = 0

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

  local value = tonumber(ms)
  if not value or value > 1000000 then
    error("invalid measurement")
  end

  if not values[service] then
    values[service] = {}
  end
  local list = values[service]
  list[#list + 1] = value
  samples = samples + 1
  if samples > 500 then
    error("too many records")
  end
end

local services = {}
for service in pairs(values) do
  services[#services + 1] = service
end
table.sort(services)

local slow = json.array()
for _, service in ipairs(services) do
  local list = values[service]
  table.sort(list)
  local rank = math.ceil(95 * #list / 100)
  local p95 = list[rank]
  if p95 > request.budget_ms then
    slow[#slow + 1] = {service = service, p95 = p95}
  end
end

rover.result({slow = slow, samples = samples})
