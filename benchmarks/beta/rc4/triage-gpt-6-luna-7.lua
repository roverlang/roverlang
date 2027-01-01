local request = rover.input()

assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local records = {}
local seen_pages = {}
local page = 1
local pages = 0

while true do
  assert(pages < 10, "too many pages")
  assert(not seen_pages[page], "repeated page")
  seen_pages[page] = true

  local url = request.origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "incident request failed")

  local payload = json.decode(reply.body)
  assert(type(payload) == "table" and type(payload.items) == "table", "invalid page")
  pages = pages + 1

  for _, record in ipairs(payload.items) do
    assert(type(record) == "table"
      and type(record.id) == "string"
      and (record.state == "open" or record.state == "closed")
      and (record.severity == "P1" or record.severity == "P2" or record.severity == "P3"),
      "invalid incident")
    records[record.id] = {state = record.state, severity = record.severity}
  end

  local next_page = payload.next
  if next_page == json.null then
    break
  end
  assert(type(next_page) == "number"
    and next_page > 0
    and next_page % 1 == 0,
    "invalid next page")
  assert(not seen_pages[next_page], "repeated page")
  assert(pages < 10, "too many pages")
  page = next_page
end

local ids = {}
for id, record in pairs(records) do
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
for _, record in ipairs(ids) do
  open[#open + 1] = record.id
end

rover.result({open = open, pages = pages})
