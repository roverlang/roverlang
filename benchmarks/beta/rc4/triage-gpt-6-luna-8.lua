local request = rover.input()
if type(request) ~= "table" or type(request.origin) ~= "string" then
  error("invalid input")
end

local seen_pages = {}
local incidents = {}
local page = 1
local pages = 0

while page ~= json.null do
  if type(page) ~= "number" or page < 1 or page % 1 ~= 0 then
    error("invalid page")
  end
  if seen_pages[page] then
    error("repeated page")
  end
  if pages >= 10 then
    error("page limit exceeded")
  end
  seen_pages[page] = true

  local url = request.origin .. "/incidents?page=" .. tostring(page)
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

  for _, item in ipairs(data.items) do
    if type(item) ~= "table" or type(item.id) ~= "string"
      or (item.state ~= "open" and item.state ~= "closed")
      or (item.severity ~= "P1" and item.severity ~= "P2" and item.severity ~= "P3") then
      error("invalid incident")
    end
    incidents[item.id] = {state = item.state, severity = item.severity}
  end

  pages = pages + 1
  if data.next == json.null then
    page = json.null
  elseif type(data.next) == "number" and data.next >= 1 and data.next % 1 == 0 then
    page = data.next
  else
    error("invalid next page")
  end
end

local open = json.array()
for id, incident in pairs(incidents) do
  if incident.state == "open" and incident.severity ~= "P3" then
    open[#open + 1] = {id = id, severity = incident.severity}
  end
end

table.sort(open, function(a, b)
  if a.severity ~= b.severity then
    return a.severity < b.severity
  end
  return a.id < b.id
end)

local ids = json.array()
for _, incident in ipairs(open) do
  ids[#ids + 1] = incident.id
end

rover.result({open = ids, pages = pages})
