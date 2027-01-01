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
    error("incident request failed")
  end

  local body = json.decode(reply.body)
  if type(body) ~= "table" or type(body.items) ~= "table" then
    error("invalid incident response")
  end

  for _, record in ipairs(body.items) do
    if type(record) ~= "table"
      or type(record.id) ~= "string"
      or (record.state ~= "open" and record.state ~= "closed")
      or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
      error("invalid incident record")
    end
    incidents[record.id] = {state = record.state, severity = record.severity}
  end

  pages = pages + 1
  if body.next == json.null then
    page = json.null
  elseif type(body.next) == "number" and body.next > 0 and body.next % 1 == 0 then
    page = body.next
  else
    error("invalid next page")
  end
end

local ids = {}
for id, record in pairs(incidents) do
  if record.state == "open" and record.severity ~= "P3" then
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
for i, item in ipairs(ids) do
  open[i] = item.id
end

rover.result({open = open, pages = pages})
