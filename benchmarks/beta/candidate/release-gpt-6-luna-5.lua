local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table" or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or not regex.is_match("^[0-9a-f]{64}$", record.sha256) then
    error("invalid manifest")
  end

  local name = record.path
  if name == "" or name:find("\\", 1, true) or name:find(":", 1, true)
      or name:sub(1, 1) == "/" or name:sub(-1) == "/" then
    error("invalid manifest")
  end
  for segment in name:gmatch("[^/]+") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end
  if name:find("//", 1, true) or expected[name] then error("invalid manifest") end
  expected[name] = record.sha256
end

local inventory = fs.glob("**/*", "input/dist")
local actual = {}
for _, rel in ipairs(inventory) do
  local info = fs.stat(path.join({"input/dist", rel}))
  if info.kind == "file" then actual[rel] = true end
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
for name, digest in pairs(expected) do
  if not actual[name] then
    missing[#missing + 1] = name
  elseif hash.sha256(path.join({"input/dist", name})) ~= digest then
    changed[#changed + 1] = name
  end
end
for name in pairs(actual) do
  if expected[name] == nil then unexpected[#unexpected + 1] = name end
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
