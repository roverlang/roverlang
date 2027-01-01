local limit = rover.input().max_files
assert(math.type(limit) == "integer" and limit >= 0 and limit <= 100)
local root = "input/uploads"
local files = fs.glob("**/*",root)
assert(#files <= limit)
local buckets, groups, redundant = {}, json.array(), 0
for _, name in ipairs(files) do
    -- Hash the file itself so binary payloads never enter a Lua text value.
    local digest = hash.sha256(path.join({root,name}))
    buckets[digest] = buckets[digest] or {}
    table.insert(buckets[digest],name)
end
for _, group in pairs(buckets) do
    if #group > 1 then
        table.sort(group)
        table.insert(groups,group)
        redundant = redundant + #group - 1
    end
end
table.sort(groups,function(a,b) return a[1] < b[1] end)
rover.result({groups=groups,redundant=redundant})
