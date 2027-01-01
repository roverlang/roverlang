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
  if path == ""
      or path:find("\\", 1, true)
      or path:find(":", 1, true) then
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

local files = fs.glob("**", "input/dist")
local actual = {}
for _, path in ipairs(files) do
  actual[path] = true
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

local expected_paths = {}
for path in pairs(expected) do
  expected_paths[#expected_paths + 1] = path
end
table.sort(expected_paths)

for _, path in ipairs(expected_paths) do
  if not actual[path] then
    missing[#missing + 1] = path
  else
    local hash_ok, digest = pcall(hash.sha256, "input/dist/" .. path)
    if not hash_ok or digest ~= expected[path] then
      changed[#changed + 1] = path
    end
  end
end

for path in pairs(actual) do
  if expected[path] == nil then
    unexpected[#unexpected + 1] = path
  end
end
table.sort(unexpected)

rover.result({
  missing = missing,
  changed = changed,
  unexpected = unexpected,
  ready = #missing == 0 and #changed == 0 and #unexpected == 0
})
