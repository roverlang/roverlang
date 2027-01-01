local input = rover.input()
if type(input) ~= "table" or type(input.origin) ~= "string" then
  error("invalid input")
end

local incidents = {}
local seen_pages = {}
local page = 1
local pages = 0

while true do
  if type(page) ~= "number" or page < 1 or page % 1 ~= 0 then
    error("invalid page")
  end
  if seen_pages[page] then
    error("repeated page")
  end
  if pages >= 10 then
    error("too many pages")
  end
  seen_pages[page] = true

  local reply = http.request(input.origin .. "/incidents?page=" .. tostring(page), {
    method = "GET"
  })
  if reply.status == 503 then
    reply = http.request(input.origin .. "/incidents?page=" .. tostring(page), {
      method = "GET"
    })
  end
  if reply.status ~= 200 then
    error("incident request failed")
  end

  local data = json.decode(reply.body)
  if type(data) ~= "table" or type(data.items) ~= "table" then
    error("invalid incident response")
  end

  for _, record in ipairs(data.items) do
    if type(record) ~= "table"
      or type(record.id) ~= "string"
      or (record.state ~= "open" and record.state ~= "closed")
      or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
      error("invalid incident record")
    end
    incidents[record.id] = {state = record.state, severity = record.severity}
  end

  pages = pages + 1
  if data.next == json.null then
    break
  end
  if type(data.next) ~= "number" or data.next < 1 or data.next % 1 ~= 0 then
    error("invalid next page")
  end
  page = data.next
end

local open = json.array()
for id, record in pairs(incidents) do
  if record.state == "open" and record.severity ~= "P3" then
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
