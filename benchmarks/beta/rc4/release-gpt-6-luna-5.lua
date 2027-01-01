local request = rover.input()

assert(type(request) == "table", "invalid input")
local manifest = json.read("input/manifest.json")
assert(type(manifest) == "table", "invalid manifest")

local expected = {}
for _, record in ipairs(manifest) do
  assert(type(record) == "table", "invalid manifest record")
  local relative_path = record.path
  local digest = record.sha256
  assert(type(relative_path) == "string" and #relative_path > 0, "invalid manifest path")
  assert(not relative_path:find("[\\:]"), "invalid manifest path")
  assert(type(digest) == "string" and digest:match("^[0-9a-f]+$") and #digest == 64, "invalid manifest digest")

  for segment in relative_path:gmatch("[^/]+") do
    assert(segment ~= "." and segment ~= "..", "invalid manifest path")
  end
  assert(not relative_path:match("^/") and not relative_path:match("//") and not relative_path:match("/$"), "invalid manifest path")
  assert(not expected[relative_path], "duplicate manifest path")
  expected[relative_path] = digest
end

local actual = {}
for _, relative_path in ipairs(fs.walk("input/dist")) do
  local stat = fs.stat(path.join({"input/dist", relative_path}))
  if stat.kind == "file" then
    actual[relative_path] = true
  end
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

for relative_path, digest in pairs(expected) do
  if not actual[relative_path] then
    missing[#missing + 1] = relative_path
  elseif hash.sha256(path.join({"input/dist", relative_path})) ~= digest then
    changed[#changed + 1] = relative_path
  end
end

for relative_path in pairs(actual) do
  if not expected[relative_path] then
    unexpected[#unexpected + 1] = relative_path
  end
end

table.sort(missing)
table.sort(changed)
table.sort(unexpected)

local ready = #missing == 0 and #changed == 0 and #unexpected == 0
rover.result({
  missing = missing,
  changed = changed,
  unexpected = unexpected,
  ready = ready
})
