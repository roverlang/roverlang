local request = json.read("input/request.json")
local seen = {}
local mismatch = json.array()

for _, entry in ipairs(request.files) do
  local name = entry.name
  local digest = entry.sha256

  assert(type(name) == "string" and regex.is_match("^[a-z][a-z0-9]{0,20}[.]bin$", name), "invalid filename")
  assert(type(digest) == "string" and regex.is_match("^[0-9a-f]{64}$", digest), "invalid SHA-256")
  assert(not seen[name], "duplicate filename")
  seen[name] = true

  local file = "input/" .. name
  local info = fs.stat(file)
  assert(info.kind == "file", "missing file")
  if hash.sha256(file) ~= digest then
    mismatch[#mismatch + 1] = name
  end
end

table.sort(mismatch)
rover.result({checked = #request.files, mismatch = mismatch})
