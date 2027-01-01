local request = rover.input()

assert(type(request) == "table" and type(request.origin) == "string", "invalid input")

local seen_pages = {}
local records = {}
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

  assert(reply.status == 200, "request failed")

  local data = json.decode(reply.body)
  assert(type(data) == "table" and type(data.items) == "table", "invalid page")

  pages = pages + 1

  for _, record in ipairs(data.items) do
    assert(type(record) == "table", "invalid incident")
    assert(type(record.id) == "string", "invalid incident")
    assert(record.state == "open" or record.state == "closed", "invalid incident")
    assert(record.severity == "P1" or record.severity == "P2" or record.severity == "P3", "invalid incident")
    records[record.id] = {state = record.state, severity = record.severity}
  end

  if data.next == json.null then
    break
  end

  assert(type(data.next) == "number" and data.next % 1 == 0 and data.next > 0, "invalid next page")
  page = data.next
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
