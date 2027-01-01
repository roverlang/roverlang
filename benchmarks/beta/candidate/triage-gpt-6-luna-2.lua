local input = rover.input()

if type(input) ~= "table" or type(input.origin) ~= "string" then
  error("invalid input")
end

local origin = input.origin
local host, port = origin:match("^http://(127%.0%.0%.1):(%d+)$")
if not host then
  host, port = origin:match("^http://(localhost):(%d+)$")
end
if not host then
  host, port = origin:match("^http://(%[::1%]):(%d+)$")
end
if not host then
  host = origin:match("^http://(127%.0%.0%.1)$")
    or origin:match("^http://(localhost)$")
    or origin:match("^http://(%[::1%])$")
end
if not host or (port and (tonumber(port) < 1 or tonumber(port) > 65535)) then
  error("invalid origin")
end

local seen_pages = {}
local incidents = {}
local page = 1
local pages = 0

while true do
  if seen_pages[page] then
    error("repeated page")
  end
  if pages >= 10 then
    error("page limit exceeded")
  end

  seen_pages[page] = true
  local url = origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  if reply.status ~= 200 then
    error("request failed")
  end

  local data = json.decode(reply.body)
  if type(data) ~= "table" or type(data.items) ~= "table" then
    error("invalid response")
  end

  for _, record in ipairs(data.items) do
    if type(record) ~= "table"
      or type(record.id) ~= "string"
      or (record.state ~= "open" and record.state ~= "closed")
      or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
      error("invalid incident")
    end
    incidents[record.id] = {state = record.state, severity = record.severity}
  end

  pages = pages + 1
  if data.next == json.null then
    break
  end
  if type(data.next) ~= "number" or data.next < 1 or data.next % 1 ~= 0 then
    error("invalid pagination")
  end
  if seen_pages[data.next] then
    error("repeated page")
  end
  page = data.next
end

local ordered = json.array()
for id, record in pairs(incidents) do
  if record.state == "open" and (record.severity == "P1" or record.severity == "P2") then
    ordered[#ordered + 1] = {id = id, severity = record.severity}
  end
end

table.sort(ordered, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local open = json.array()
for _, record in ipairs(ordered) do
  open[#open + 1] = record.id
end

rover.result({open = open, pages = pages})
