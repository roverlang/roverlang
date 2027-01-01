local input = rover.input()

if type(input) ~= "table" or type(input.origin) ~= "string" then
  error("invalid input")
end

local origin = input.origin
if not origin:match("^http://127%.0%.0%.1:%d+$")
   and not origin:match("^http://localhost:%d+$")
   and not origin:match("^http://%[::1%]:%d+$") then
  error("invalid origin")
end

local pages = 0
local seen = {}
local incidents = {}

local function fetch(page)
  local reply = http.request(origin .. "/incidents?page=" .. page, {
    method = "GET",
    timeout = 5
  })
  if reply.status == 503 then
    reply = http.request(origin .. "/incidents?page=" .. page, {
      method = "GET",
      timeout = 5
    })
  end
  if reply.status ~= 200 then
    error("incident request failed")
  end
  local data = json.decode(reply.body)
  if type(data) ~= "table" or type(data.items) ~= "table" then
    error("invalid incident page")
  end
  return data
end

local page = 1
while true do
  if seen[page] then
    error("repeated page")
  end
  if pages >= 10 then
    error("page limit exceeded")
  end
  seen[page] = true

  local data = fetch(page)
  pages = pages + 1

  for _, record in ipairs(data.items) do
    if type(record) ~= "table"
       or type(record.id) ~= "string"
       or (record.state ~= "open" and record.state ~= "closed")
       or (record.severity ~= "P1" and record.severity ~= "P2" and record.severity ~= "P3") then
      error("invalid incident record")
    end
    incidents[record.id] = {
      state = record.state,
      severity = record.severity
    }
  end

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
  if record.state == "open" and (record.severity == "P1" or record.severity == "P2") then
    open[#open + 1] = { id = id, severity = record.severity }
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

rover.result({ open = ids, pages = pages })
