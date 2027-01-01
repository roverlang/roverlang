local request = rover.input()

local function fail(message)
  error(message, 0)
end

local function valid_path(value)
  if type(value) ~= "string" or value == "" then
    return false
  end
  if value:find("\\", 1, true) or value:find(":", 1, true) then
    return false
  end
  for segment in (value .. "/"):gmatch("(.-)/") do
    if segment == "" or segment == "." or segment == ".." then
      return false
    end
  end
  return true
end

local manifest_ok, manifest = pcall(json.read, "input/manifest.json")
if not manifest_ok then
  fail("invalid manifest")
end
if type(manifest) ~= "table" then
  fail("invalid manifest")
end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or not valid_path(record.path)
      or type(record.sha256) ~= "string"
      or not record.sha256:match("^[0-9a-f]+$")
      or #record.sha256 ~= 64
      or expected[record.path] ~= nil then
    fail("invalid manifest")
  end
  expected[record.path] = record.sha256
end

local inventory_ok, inventory = pcall(fs.walk, "input/dist")
if not inventory_ok then
  fail("cannot inspect build")
end

local actual = {}
for _, entry in ipairs(inventory) do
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
  else
    local filepath = path.join({"input/dist", relative_path})
    local hash_ok, actual_digest = pcall(hash.sha256, filepath)
    if not hash_ok then
      fail("cannot inspect build")
    end
    if actual_digest ~= digest then
      changed[#changed + 1] = relative_path
    end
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
