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
    error("invalid manifest")
  end

  if record.path:sub(1, 1) == "/"
      or record.path:sub(-1) == "/"
      or record.path:find("//", 1, true)
      or expected[record.path] ~= nil then
    error("invalid manifest")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end

  expected[record.path] = record.sha256
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()
local found = {}

for _, relative in ipairs(fs.walk("input/dist")) do
  local full_path = path.join({"input/dist", relative})
  if fs.stat(full_path).kind == "file" then
    found[relative] = true
    local wanted = expected[relative]
    if wanted == nil then
      unexpected[#unexpected + 1] = relative
    elseif hash.sha256(full_path) ~= wanted then
      changed[#changed + 1] = relative
    end
  end
end

for relative in pairs(expected) do
  if not found[relative] then
    missing[#missing + 1] = relative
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
