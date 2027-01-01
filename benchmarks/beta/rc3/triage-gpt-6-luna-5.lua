local input = rover.input()
assert(type(input) == "table" and type(input.origin) == "string", "invalid input")

local seen_pages = {}
local incidents = {}
local page = 1
local pages = 0

while page ~= json.null do
  assert(type(page) == "number" and page > 0 and page % 1 == 0, "invalid page")
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "page limit exceeded")
  seen_pages[page] = true

  local url = input.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "request failed")

  local data = json.decode(reply.body)
  assert(type(data) == "table" and type(data.items) == "table", "invalid response")
  for _, item in ipairs(data.items) do
    assert(type(item) == "table"
      and type(item.id) == "string"
      and (item.state == "open" or item.state == "closed")
      and (item.severity == "P1" or item.severity == "P2" or item.severity == "P3"),
      "invalid incident")
    incidents[item.id] = {state = item.state, severity = item.severity}
  end

  pages = pages + 1
  page = data.next
  assert(page == json.null or (type(page) == "number" and page > 0 and page % 1 == 0), "invalid next page")
end

local open = json.array()
local ids = {}
for id, incident in pairs(incidents) do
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

for _, incident in ipairs(ids) do
  open[#open + 1] = incident.id
end

rover.result({open = open, pages = pages})
