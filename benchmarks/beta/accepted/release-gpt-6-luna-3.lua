local input = rover.input()

if type(input) ~= "table" then
  error("invalid input")
end

local ok, manifest = pcall(json.read, "input/manifest.json")
if not ok or type(manifest) ~= "table" then
  error("invalid manifest")
end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or #record.sha256 ~= 64
      or not record.sha256:match("^[0-9a-f]+$") then
    error("invalid manifest")
  end

  local path = record.path
  if path == "" or path:find("\\", 1, true) or path:find(":", 1, true) then
    error("invalid manifest")
  end

  for segment in (path .. "/"):gmatch("(.-)/") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end

  if expected[path] ~= nil then
    error("invalid manifest")
  end
  expected[path] = record.sha256
end

local walked_ok, entries = pcall(fs.walk, "input/dist")
if not walked_ok or type(entries) ~= "table" then
  error("cannot inspect build")
end

local files = {}
for _, entry in ipairs(entries) do
  local info_ok, info = pcall(fs.stat, "input/dist/" .. entry)
  if not info_ok then
    error("cannot inspect build")
  end
  if info.kind == "file" then
    files[entry] = true
  end
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

for path, digest in pairs(expected) do
  if not files[path] then
    missing[#missing + 1] = path
  else
    local hash_ok, actual = pcall(hash.sha256, "input/dist/" .. path)
    if not hash_ok then
      error("cannot inspect build")
    end
    if actual ~= digest then
      changed[#changed + 1] = path
    end
  end
end

for path in pairs(files) do
  if expected[path] == nil then
    unexpected[#unexpected + 1] = path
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
