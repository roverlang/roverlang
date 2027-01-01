local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local entries = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table" or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or not record.sha256:match("^[0-9a-f]+$")
      or #record.sha256 ~= 64 then
    error("invalid manifest")
  end

  local name = record.path
  if name == "" or name:find("[\\:]") or name:sub(1, 1) == "/"
      or name:sub(-1) == "/" then
    error("invalid manifest")
  end

  for segment in name:gmatch("[^/]+") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end
  if name:find("//", 1, true) or entries[name] then error("invalid manifest") end
  entries[name] = record.sha256
end

local inventory = fs.glob("**/*", "input/dist")
local missing = json.array()
local changed = json.array()
local unexpected = json.array()
local seen = {}

for _, relative in ipairs(inventory) do
  seen[relative] = true
  local expected = entries[relative]
  if expected == nil then
    unexpected[#unexpected + 1] = relative
  elseif hash.sha256(path.join({"input/dist", relative})) ~= expected then
    changed[#changed + 1] = relative
  end
end

for relative in pairs(entries) do
  if not seen[relative] then missing[#missing + 1] = relative end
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
