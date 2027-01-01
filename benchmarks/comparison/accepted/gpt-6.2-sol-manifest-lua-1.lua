local request = json.read('input/request.json')
local seen = {}
local mismatch = json.array()

for _, entry in ipairs(request.files) do
    local name = entry.name
    local expected = entry.sha256

    assert(#name <= 25 and name:match("^[a-z][a-z0-9]*%.bin$"), "invalid file name")
    assert(#expected == 64 and expected:match("^[0-9a-f]+$"), "invalid SHA-256")
    assert(not seen[name], "duplicate file name")
    seen[name] = true

    if hash.sha256("input/" .. name) ~= expected then
        mismatch[#mismatch + 1] = name
    end
end

table.sort(mismatch)
rover.result({checked = #request.files, mismatch = mismatch})
