local _input = rover.input()

local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then
  error("invalid manifest")
end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or record.path == ""
      or record.path:find("\\", 1, true)
      or record.path:find(":", 1, true)
      or #record.sha256 ~= 64
      or not record.sha256:match("^[0-9a-f]+$") then
    error("invalid manifest record")
  end

  if record.path:sub(1, 1) == "/"
      or record.path:sub(-1) == "/"
      or record.path:find("//", 1, true) then
    error("invalid manifest path")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then
      error("invalid manifest path")
    end
  end

  if expected[record.path] ~= nil then
    error("duplicate manifest path")
  end
  expected[record.path] = record.sha256
end

local actual = {}
for _, relative in ipairs(fs.walk("input/dist")) do
  local full_path = path.join({"input/dist", relative})
  if fs.stat(full_path).kind == "file" then
    actual[relative] = true
  end
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

local expected_paths = {}
for relative in pairs(expected) do
  expected_paths[#expected_paths + 1] = relative
end
table.sort(expected_paths)

for _, relative in ipairs(expected_paths) do
  if not actual[relative] then
    missing[#missing + 1] = relative
  elseif hash.sha256(path.join({"input/dist", relative})) ~= expected[relative] then
    changed[#changed + 1] = relative
  end
end

local actual_paths = {}
for relative in pairs(actual) do
  actual_paths[#actual_paths + 1] = relative
end
table.sort(actual_paths)

for _, relative in ipairs(actual_paths) do
  if expected[relative] == nil then
    unexpected[#unexpected + 1] = relative
  end
end

rover.result({
  missing = missing,
  changed = changed,
  unexpected = unexpected,
  ready = #missing == 0 and #changed == 0 and #unexpected == 0
})
