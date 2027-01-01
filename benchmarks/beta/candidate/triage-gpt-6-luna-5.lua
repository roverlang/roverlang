local input = rover.input()

if type(input) ~= "table" or type(input.origin) ~= "string"
    or not (input.origin == "http://127.0.0.1" or input.origin:match("^http://127%.0%.0%.1:%d+$")) then
  error("invalid origin")
end

local origin = input.origin
local page = 1
local seen = {}
local incidents = {}
local pages = 0

while page ~= json.null do
  if type(page) ~= "number" or page < 1 or page % 1 ~= 0 or seen[page] then
    error("invalid or repeated page")
  end
  if pages >= 10 then
    error("page limit exceeded")
  end

  seen[page] = true
  local url = origin .. "/incidents?page=" .. tostring(page)
  local reply = http.request(url, {method = "GET"})
  if reply.status == 503 then
    reply = http.request(url, {method = "GET"})
  end
  if reply.status ~= 200 then
    error("incident request failed")
  end

  local data = json.decode(reply.body)
  if type(data) ~= "table" or type(data.items) ~= "table" or data.next == nil then
    error("invalid incident response")
  end

  for _, item in ipairs(data.items) do
    if type(item) ~= "table" or type(item.id) ~= "string"
        or (item.state ~= "open" and item.state ~= "closed")
        or (item.severity ~= "P1" and item.severity ~= "P2" and item.severity ~= "P3") then
      error("invalid incident record")
    end
    incidents[item.id] = {state = item.state, severity = item.severity}
  end

  pages = pages + 1
  page = data.next
end

local open = json.array()
for id, item in pairs(incidents) do
  if item.state == "open" and (item.severity == "P1" or item.severity == "P2") then
    open[#open + 1] = {id = id, severity = item.severity}
  end
end

table.sort(open, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local ids = json.array()
for _, item in ipairs(open) do
  ids[#ids + 1] = item.id
end

rover.result({open = ids, pages = pages})
