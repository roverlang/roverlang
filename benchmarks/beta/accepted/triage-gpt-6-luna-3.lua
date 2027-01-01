local input = rover.input()
if type(input) ~= "table" or type(input.origin) ~= "string" then
  error("invalid input")
end

local origin = input.origin
local incidents = {}
local seen_pages = {}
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
  local url = origin .. "/incidents?page=" .. tostring(page)
  local response = http.request(url, { method = "GET" })
  if response.status == 503 then
    response = http.request(url, { method = "GET" })
  end
  if response.status ~= 200 then
    error("request failed")
  end

  local data = json.decode(response.body)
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
    incidents[record.id] = { state = record.state, severity = record.severity }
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

local severity_order = { P1 = 1, P2 = 2, P3 = 3 }
local open = {}
for id, record in pairs(incidents) do
  if record.state == "open" and record.severity ~= "P3" then
    open[#open + 1] = { id = id, severity = record.severity }
  end
end

table.sort(open, function(a, b)
  if severity_order[a.severity] ~= severity_order[b.severity] then
    return severity_order[a.severity] < severity_order[b.severity]
  end
  return a.id < b.id
end)

local ids = json.array()
for i, record in ipairs(open) do
  ids[i] = record.id
end

rover.result({ open = ids, pages = pages })
