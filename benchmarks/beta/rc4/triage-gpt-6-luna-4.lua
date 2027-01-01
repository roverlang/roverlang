local request = rover.input()

assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local records = {}
local seen_pages = {}
local page = 1
local pages = 0

while page ~= json.null do
  assert(type(page) == "number" and page >= 1 and page % 1 == 0, "invalid page")
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "page limit exceeded")

  seen_pages[page] = true
  local url = request.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "incident request failed")

  local body = json.decode(reply.body)
  assert(type(body) == "table" and type(body.items) == "table", "invalid response")

  for _, item in ipairs(body.items) do
    assert(type(item) == "table"
      and type(item.id) == "string"
      and (item.state == "open" or item.state == "closed")
      and (item.severity == "P1" or item.severity == "P2" or item.severity == "P3"),
      "invalid incident")
    records[item.id] = {state = item.state, severity = item.severity}
  end

  pages = pages + 1
  local next_page = body.next
  assert(next_page == json.null or
    (type(next_page) == "number" and next_page >= 1 and next_page % 1 == 0),
    "invalid next page")
  if next_page ~= json.null then
    assert(not seen_pages[next_page], "repeated page")
    assert(pages < 10, "page limit exceeded")
  end
  page = next_page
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
