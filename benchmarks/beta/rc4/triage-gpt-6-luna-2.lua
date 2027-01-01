local request = rover.input()
assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local seen_pages = {}
local incidents = {}
local page = 1
local pages = 0

while page ~= json.null do
  assert(type(page) == "number" and page > 0 and page % 1 == 0, "invalid page")
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "page limit exceeded")
  seen_pages[page] = true

  local url = request.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "request failed")

  local data = json.decode(reply.body)
  assert(type(data) == "table" and type(data.items) == "table", "invalid response")
  pages = pages + 1

  for _, record in ipairs(data.items) do
    assert(type(record) == "table"
      and type(record.id) == "string"
      and (record.state == "open" or record.state == "closed")
      and (record.severity == "P1" or record.severity == "P2" or record.severity == "P3"),
      "invalid incident")
    incidents[record.id] = {state = record.state, severity = record.severity}
  end

  local next_page = data.next
  if next_page ~= json.null then
    assert(type(next_page) == "number" and next_page > 0 and next_page % 1 == 0, "invalid next page")
    assert(not seen_pages[next_page], "repeated page")
    assert(pages < 10, "page limit exceeded")
  end
  page = next_page
end

local ids = {}
for id, record in pairs(incidents) do
  if record.state == "open" and (record.severity == "P1" or record.severity == "P2") then
    ids[#ids + 1] = {id = id, severity = record.severity}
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
