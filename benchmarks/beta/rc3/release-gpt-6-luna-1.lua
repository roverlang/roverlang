local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or #record.sha256 ~= 64
      or not regex.is_match("^[0-9a-f]{64}$", record.sha256) then
    error("invalid manifest")
  end

  local rel = record.path
  if rel == ""
      or rel:sub(1, 1) == "/"
      or rel:find("\\", 1, true)
      or rel:find(":", 1, true)
      or rel:find("//", 1, true)
      or rel:sub(-1) == "/" then
    error("invalid manifest")
  end

  for segment in rel:gmatch("[^/]+") do
    if segment == "." or segment == ".." then error("invalid manifest") end
  end

  if expected[rel] ~= nil then error("invalid manifest") end
  expected[rel] = record.sha256
end

local inventory = fs.glob("**", "input/dist")
local missing, changed, unexpected = json.array(), json.array(), json.array()
local seen = {}

for _, relative in ipairs(inventory) do
  local rel = relative:gsub("\\", "/")
  local digest = expected[rel]
  if digest ~= nil then
    seen[rel] = true
    if hash.sha256(path.join({"input/dist", relative})) ~= digest then
      changed[#changed + 1] = rel
    end
  else
    unexpected[#unexpected + 1] = rel
  end
end

for rel in pairs(expected) do
  if not seen[rel] then missing[#missing + 1] = rel end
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
