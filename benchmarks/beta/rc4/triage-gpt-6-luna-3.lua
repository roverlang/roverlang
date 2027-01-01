local request = rover.input()

assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local seen_pages = {}
local incidents = {}
local page = 1
local pages = 0

while page ~= json.null do
  assert(type(page) == "number" and page > 0 and page % 1 == 0, "invalid page")
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "too many pages")

  seen_pages[page] = true

  local url = request.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "incident request failed")

  local payload = json.decode(reply.body)
  assert(type(payload) == "table" and type(payload.items) == "table", "invalid response")

  for _, item in ipairs(payload.items) do
    assert(type(item) == "table"
      and type(item.id) == "string"
      and (item.state == "open" or item.state == "closed")
      and (item.severity == "P1" or item.severity == "P2" or item.severity == "P3"),
      "invalid incident")
    incidents[item.id] = {state = item.state, severity = item.severity}
  end

  pages = pages + 1
  local next_page = payload.next
  if next_page == json.null then
    page = json.null
  else
    assert(type(next_page) == "number" and next_page > 0 and next_page % 1 == 0, "invalid next page")
    page = next_page
  end
end

local ids = json.array()
local selected = {}
for id, incident in pairs(incidents) do
  if incident.state == "open" and (incident.severity == "P1" or incident.severity == "P2") then
    selected[#selected + 1] = {id = id, severity = incident.severity}
  end
end

table.sort(selected, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

for _, incident in ipairs(selected) do
  ids[#ids + 1] = incident.id
end

rover.result({open = ids, pages = pages})
