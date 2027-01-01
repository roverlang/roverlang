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
      or not record.sha256:match("^[0-9a-f]+$")
      or record.path == ""
      or record.path:find("\\", 1, true)
      or record.path:find(":", 1, true)
      or record.path:sub(1, 1) == "/"
      or record.path:sub(-1) == "/"
      or record.path:find("//", 1, true) then
    error("invalid manifest record")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." or segment == "" then
      error("invalid manifest path")
    end
  end

  if expected[record.path] ~= nil then
    error("duplicate manifest path")
  end
  expected[record.path] = record.sha256
end

local files = fs.glob("**/*", "input/dist")
local actual = {}
for _, path in ipairs(files) do
  actual[path] = true
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

for path, digest in pairs(expected) do
  if not actual[path] then
    missing[#missing + 1] = path
  elseif hash.sha256("input/dist/" .. path) ~= digest then
    changed[#changed + 1] = path
  end
end

for path in pairs(actual) do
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
