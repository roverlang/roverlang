local manifest = json.read("input/manifest.json")
assert(type(manifest) == "table", "invalid manifest")
local expected = {}
for _, record in ipairs(manifest) do
  assert(type(record) == "table", "invalid manifest record")
  local name, digest = record.path, record.sha256
  assert(type(name) == "string" and name ~= "" and not name:find("\\", 1, true) and not name:find(":", 1, true), "invalid manifest path")
  assert(type(digest) == "string" and digest:match("^[0-9a-f]+$") and #digest == 64, "invalid manifest digest")
  for segment in name:gmatch("[^/]+") do
    assert(segment ~= "." and segment ~= "..", "invalid manifest path")
  end
  assert(not name:match("^/") and not name:match("/$") and not name:find("//", 1, true), "invalid manifest path")
  assert(not expected[name], "duplicate manifest path")
  expected[name] = digest
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
local seen = {}
for _, name in ipairs(fs.glob("**", "input/dist")) do
  local rel = name:gsub("\\", "/")
  seen[rel] = true
  if not expected[rel] then
    unexpected[#unexpected + 1] = rel
  elseif hash.sha256(path.join({"input", "dist", name})) ~= expected[rel] then
    changed[#changed + 1] = rel
  end
end
for name in pairs(expected) do
  if not seen[name] then missing[#missing + 1] = name end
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
