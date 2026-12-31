local origin, page = rover.input().origin, 1
local seen, latest, pages = {}, {}, 0
while page ~= json.null do
    assert(math.type(page) == "integer" and page > 0 and not seen[page] and pages < 10)
    seen[page] = true
    local url = origin .. "/incidents?page=" .. page
    local reply = http.request(url, {timeout=2})
    if reply.status == 503 then reply = http.request(url, {timeout=2}) end
    assert(reply.status == 200, "incident service unavailable")
    local body = json.decode(reply.body)
    for _, item in ipairs(body.items) do latest[item.id] = item end
    page, pages = body.next, pages + 1
end
local open = json.array()
for id, item in pairs(latest) do
    if item.state == "open" and item.severity ~= "P3" then table.insert(open, id) end
end
table.sort(open, function(a,b)
    local x,y = latest[a].severity, latest[b].severity
    if x == y then return a < b end
    return x < y
end)
rover.result({open=open, pages=pages})
