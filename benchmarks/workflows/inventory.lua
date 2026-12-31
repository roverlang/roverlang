-- Identify duplicate artifacts by content, returning only repeated groups.
local groups = {}
for _, name in ipairs(fs.glob("**/*", "artifacts")) do
    local hash = hash.sha256(path.join({"artifacts", name}))
    groups[hash] = groups[hash] or {}
    table.insert(groups[hash], name)
end
local repeated = {}
for hash, names in pairs(groups) do
    if #names > 1 then repeated[hash] = names end
end
rover.result(repeated)
