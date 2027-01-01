local request = rover.input()

assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local records = {}
local seen = {}
local page = 1
local pages = 0

while true do
  assert(pages < 10, "page limit exceeded")
  assert(not seen[page], "repeated page")
  seen[page] = true

  local url = request.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "incident request failed")

  local data = json.decode(reply.body)
  assert(type(data) == "table" and type(data.items) == "table", "invalid incident page")
  pages = pages + 1

  for _, incident in ipairs(data.items) do
    assert(type(incident) == "table"
      and type(incident.id) == "string"
      and (incident.state == "open" or incident.state == "closed")
      and (incident.severity == "P1" or incident.severity == "P2" or incident.severity == "P3"),
      "invalid incident record")
    records[incident.id] = {state = incident.state, severity = incident.severity}
  end

  if data.next == json.null then
    break
  end
  assert(type(data.next) == "number"
    and data.next > 0
    and data.next % 1 == 0,
    "invalid next page")
  page = data.next
end

local ids = {}
for id, incident in pairs(records) do
  if incident.state == "open" and incident.severity ~= "P3" then
    ids[#ids + 1] = {id = id, severity = incident.severity}
  end
end

table.sort(ids, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local open = json.array()
for _, incident in ipairs(ids) do
  open[#open + 1] = incident.id
end

rover.result({open = open, pages = pages})
