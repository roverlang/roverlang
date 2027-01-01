local input = rover.input()
local origin = input.origin
assert(type(origin) == "string", "invalid input")

local seen_pages = {}
local records = {}
local page = 1
local pages = 0

while page ~= json.null do
  assert(type(page) == "number" and page > 0 and page % 1 == 0, "invalid page")
  assert(not seen_pages[page], "repeated page")
  assert(pages < 10, "too many pages")
  seen_pages[page] = true

  local url = origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  assert(reply.status == 200, "incident request failed")

  local payload = json.decode(reply.body)
  assert(type(payload) == "table" and type(payload.items) == "table", "invalid response")
  pages = pages + 1

  for _, record in ipairs(payload.items) do
    assert(type(record) == "table" and type(record.id) == "string", "invalid record")
    assert(record.state == "open" or record.state == "closed", "invalid state")
    assert(record.severity == "P1" or record.severity == "P2" or record.severity == "P3", "invalid severity")
    records[record.id] = {state = record.state, severity = record.severity}
  end

  page = payload.next
end

local open = json.array()
for id, record in pairs(records) do
  if record.state == "open" and (record.severity == "P1" or record.severity == "P2") then
    open[#open + 1] = {id = id, severity = record.severity}
  end
end

table.sort(open, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local ids = json.array()
for _, record in ipairs(open) do
  ids[#ids + 1] = record.id
end

rover.result({open = ids, pages = pages})
