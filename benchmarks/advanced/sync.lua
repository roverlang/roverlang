-- Read every page before committing the replacement snapshot. Bind all remote
-- data and keep the previous snapshot if a later record violates a constraint.
local origin = rover.input().origin
local statements = {{sql="DELETE FROM catalog"}}
local seen, page, pages = {}, 1, 0
while page ~= json.null do
    assert(math.type(page) == "integer" and page > 0 and not seen[page] and pages < 10)
    seen[page], pages = true, pages + 1
    local reply = http.request(origin .. "/catalog?page=" .. page, {timeout=2})
    assert(reply.status == 200, "incomplete catalog")
    local data = json.decode(reply.body)
    assert(json.encode(data.items):sub(1,1) == "[")
    for _, row in ipairs(data.items) do
        assert(type(row.id) == "string" and row.id ~= "" and type(row.title) == "string")
        assert(#statements <= 500, "catalog too large")
        table.insert(statements, {sql="INSERT INTO catalog(id,title) VALUES (?,?)", params={row.id,row.title}})
    end
    page = data.next
end
sqlite.transaction("cache.db", statements)
rover.result({rows=#statements-1, pages=pages})
