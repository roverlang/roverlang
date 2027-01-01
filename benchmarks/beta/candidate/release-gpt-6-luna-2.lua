local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or record.path == ""
      or record.path:find("[\\:]")
      or #record.sha256 ~= 64
      or not record.sha256:match("^[0-9a-f]+$") then
    error("invalid manifest")
  end

  if record.path:sub(1, 1) == "/"
      or record.path:sub(-1) == "/"
      or record.path:find("//", 1, true) then
    error("invalid manifest")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then error("invalid manifest") end
  end

  if expected[record.path] ~= nil then error("invalid manifest") end
  expected[record.path] = record.sha256
end

local actual = {}
for _, relative in ipairs(fs.glob("**", "input/dist")) do
  actual[relative] = true
end

local missing, changed, unexpected = json.array(), json.array(), json.array()

for relative, digest in pairs(expected) do
  if not actual[relative] then
    missing[#missing + 1] = relative
  else
    local file = path.join({"input", "dist", relative})
    if hash.sha256(file) ~= digest then
      changed[#changed + 1] = relative
    end
  end
end

for relative in pairs(actual) do
  if expected[relative] == nil then
    unexpected[#unexpected + 1] = relative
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
