local input = rover.input()

if type(input) ~= "table" then
  error("invalid input")
end

local ok, manifest = pcall(json.read, "input/manifest.json")
if not ok or type(manifest) ~= "table" then
  error("invalid manifest")
end

local listed = {}
local expected = {}

for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or #record.sha256 ~= 64
      or not regex.is_match("^[0-9a-f]{64}$", record.sha256) then
    error("invalid manifest record")
  end

  local name = record.path
  if name == ""
      or name:find("\\", 1, true)
      or name:find(":", 1, true)
      or name:sub(1, 1) == "/"
      or name:sub(-1) == "/"
      or name:find("//", 1, true) then
    error("invalid manifest path")
  end

  for segment in name:gmatch("[^/]+") do
    if segment == "." or segment == ".." then
      error("invalid manifest path")
    end
  end

  if listed[name] then
    error("duplicate manifest path")
  end

  listed[name] = true
  expected[name] = record.sha256
end

local inventory = fs.glob("**", "input/dist")
local missing = json.array()
local changed = json.array()
local unexpected = json.array()
local seen = {}

for _, rel in ipairs(inventory) do
  seen[rel] = true
  if not listed[rel] then
    unexpected[#unexpected + 1] = rel
  else
    local actual = hash.sha256(path.join({"input/dist", rel}))
    if actual ~= expected[rel] then
      changed[#changed + 1] = rel
    end
  end
end

for name in pairs(listed) do
  if not seen[name] then
    missing[#missing + 1] = name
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
