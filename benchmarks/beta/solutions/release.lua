local expected, seen = {}, {}
local manifest = json.read("input/manifest.json")
assert(json.encode(manifest):sub(1,1) == "[")
for _, entry in ipairs(manifest) do
    local path, digest = entry.path, entry.sha256
    assert(type(path) == "string" and not expected[path] and not path:find("[\\:]"))
    for part in (path .. "/"):gmatch("(.-)/") do
        assert(part ~= "" and part ~= "." and part ~= "..")
    end
    assert(type(digest) == "string" and #digest == 64 and digest:match("^[0-9a-f]+$"))
    expected[path] = digest
end
-- Hash discovered names only, never a path taken directly from the manifest.
local missing, changed, unexpected = json.array(), json.array(), json.array()
for _, name in ipairs(fs.glob("**/*", "input/dist")) do
    seen[name] = true
    if not expected[name] then
        table.insert(unexpected, name)
    elseif hash.sha256(path.join({"input/dist", name})) ~= expected[name] then
        table.insert(changed, name)
    end
end
for name in pairs(expected) do
    if not seen[name] then table.insert(missing, name) end
end
table.sort(missing)
rover.result({missing=missing, changed=changed, unexpected=unexpected,
              ready=#missing + #changed + #unexpected == 0})
