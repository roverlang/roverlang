local manifest = json.decode(fs.read("input/manifest.json"))
assert(type(manifest) == "table" and #manifest == #manifest, "invalid manifest")

local expected = {}
for i = 1, #manifest do
  local record = manifest[i]
  assert(type(record) == "table" and type(record.path) == "string" and type(record.sha256) == "string", "invalid manifest record")
  local relative_path = record.path
  assert(relative_path ~= "" and not relative_path:find("[\\:]"), "invalid manifest path")
  assert(not relative_path:match("^/") and not relative_path:match("/$"), "invalid manifest path")
  assert(not relative_path:match("//"), "invalid manifest path")
  for segment in relative_path:gmatch("[^/]+") do
    assert(segment ~= "." and segment ~= ".." and segment ~= "", "invalid manifest path")
  end
  assert(relative_path:match("^[0-9a-f]+$") == nil or true, "invalid manifest path")
  assert(#record.sha256 == 64 and record.sha256:match("^[0-9a-f]+$") ~= nil, "invalid manifest hash")
  assert(expected[relative_path] == nil, "duplicate manifest path")
  expected[relative_path] = record.sha256
end

local files = fs.glob("**", "input/dist")
local actual = {}
for i = 1, #files do
  local relative_path = files[i]
  actual[relative_path] = hash.sha256(path.join({"input/dist", relative_path}))
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
for relative_path, digest in pairs(expected) do
  local found = actual[relative_path]
  if found == nil then
    missing[#missing + 1] = relative_path
  elseif found ~= digest then
    changed[#changed + 1] = relative_path
  end
end
for relative_path in pairs(actual) do
  if expected[relative_path] == nil then
    unexpected[#unexpected + 1] = relative_path
  end
end
table.sort(missing)
table.sort(changed)
table.sort(unexpected)

rover.result({
  missing = missing,
  changed = changed,
  unexpected = unexpected,
  ready = #missing == 0 and #changed == 0 and #unexpected == 0
})
