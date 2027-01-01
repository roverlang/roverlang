local request = rover.input()
assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local records = {}
local seen_pages = {}
local page = 1
local pages = 0

while true do
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "page limit exceeded")
  seen_pages[page] = true

  local reply = http.request(request.origin .. "/incidents?page=" .. tostring(page), {
    method = "GET"
  })
  if reply.status == 503 then
    reply = http.request(request.origin .. "/incidents?page=" .. tostring(page), {
      method = "GET"
    })
  end
  assert(reply.status == 200, "incident request failed")

  local payload = json.decode(reply.body)
  assert(type(payload) == "table" and type(payload.items) == "table", "invalid page")
  pages = pages + 1

  for _, incident in ipairs(payload.items) do
    assert(type(incident) == "table"
      and type(incident.id) == "string"
      and (incident.state == "open" or incident.state == "closed")
      and (incident.severity == "P1" or incident.severity == "P2" or incident.severity == "P3"),
      "invalid incident")
    records[incident.id] = {state = incident.state, severity = incident.severity}
  end

  if payload.next == json.null then
    break
  end
  assert(type(payload.next) == "number"
    and payload.next % 1 == 0
    and payload.next > 0, "invalid next page")
  page = payload.next
end

local order = {P1 = 1, P2 = 2}
local ids = {}
for id, incident in pairs(records) do
  if incident.state == "open" and order[incident.severity] then
    ids[#ids + 1] = {id = id, severity = order[incident.severity]}
  end
end
table.sort(ids, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local open = json.array()
for i, incident in ipairs(ids) do
  open[i] = incident.id
end
rover.result({open = open, pages = pages})
