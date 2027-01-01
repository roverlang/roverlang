local records = json.read("input/manifest.json")
if type(records) ~= "table" then
  error("invalid manifest")
end

local expected = {}
for i = 1, #records do
  local record = records[i]
  if type(record) ~= "table"
    or type(record.path) ~= "string"
    or type(record.sha256) ~= "string"
  then
    error("invalid manifest record")
  end

  local relative_path = record.path
  if relative_path == ""
    or relative_path:find("\\", 1, true)
    or relative_path:find(":", 1, true)
    or not regex.is_match("^[0-9a-f]{64}$", record.sha256)
  then
    error("invalid manifest record")
  end

  for segment in relative_path:gmatch("[^/]*") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest path")
    end
  end

  if expected[relative_path] ~= nil then
    error("duplicate manifest path")
  end
  expected[relative_path] = record.sha256
end

local actual = {}
for _, entry in ipairs(fs.walk("input/dist")) do
  local info = fs.stat(path.join({"input/dist", entry}))
  if info.kind == "file" then
    actual[entry] = true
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
