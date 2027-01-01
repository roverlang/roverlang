local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
    or type(record.path) ~= "string"
    or type(record.sha256) ~= "string"
    or record.path == ""
    or record.path:find("\\", 1, true)
    or record.path:find(":", 1, true)
    or not regex.is_match("^[0-9a-f]{64}$", record.sha256)
  then
    error("invalid manifest")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end
  if record.path:sub(1, 1) == "/" or record.path:sub(-1) == "/"
    or record.path:find("//", 1, true)
  then
    error("invalid manifest")
  end

  if expected[record.path] ~= nil then
    error("invalid manifest")
  end
  expected[record.path] = record.sha256
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()
local seen = {}

for _, relative_path in ipairs(fs.walk("input/dist")) do
  local info = fs.stat(path.join({"input/dist", relative_path}))
  if info.kind == "file" then
    seen[relative_path] = true
    local wanted = expected[relative_path]
    if wanted == nil then
      unexpected[#unexpected + 1] = relative_path
    elseif hash.sha256(path.join({"input/dist", relative_path})) ~= wanted then
      changed[#changed + 1] = relative_path
    end
  end
end

for relative_path, _ in pairs(expected) do
  if not seen[relative_path] then
    missing[#missing + 1] = relative_path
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
