local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
    or type(record.path) ~= "string"
    or type(record.sha256) ~= "string"
    or #record.sha256 ~= 64
    or not regex.is_match("^[0-9a-f]{64}$", record.sha256)
  then
    error("invalid manifest record")
  end

  local p = record.path
  if p == ""
    or p:find("\\", 1, true)
    or p:find(":", 1, true)
    or p:sub(1, 1) == "/"
  then
    error("invalid manifest path")
  end

  for segment in (p .. "/"):gmatch("(.-)/") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest path")
    end
  end

  if expected[p] ~= nil then error("duplicate manifest path") end
  expected[p] = record.sha256
end

local inventory = fs.glob("**", "input/dist")
local actual = {}
for _, p in ipairs(inventory) do
  actual[p] = true
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
for p, digest in pairs(expected) do
  if not actual[p] then
    missing[#missing + 1] = p
  elseif hash.sha256(path.join({"input/dist", p})) ~= digest then
    changed[#changed + 1] = p
  end
end
for p in pairs(actual) do
  if expected[p] == nil then unexpected[#unexpected + 1] = p end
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
