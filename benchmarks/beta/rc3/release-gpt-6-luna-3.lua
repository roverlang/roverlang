local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or record.path == ""
      or record.path:find("[\\:]")
      or not record.sha256:match("^[0-9a-f]+$")
      or #record.sha256 ~= 64 then
    error("invalid manifest")
  end

  for segment in record.path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then error("invalid manifest") end
  end
  if record.path:sub(1, 1) == "/"
      or record.path:sub(-1) == "/"
      or record.path:find("//", 1, true)
      or expected[record.path] then
    error("invalid manifest")
  end
  expected[record.path] = record.sha256
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
local actual = fs.glob("**/*", "input/dist")
local seen = {}

for _, relative_path in ipairs(actual) do
  seen[relative_path] = true
  local digest = expected[relative_path]
  if digest == nil then
    unexpected[#unexpected + 1] = relative_path
  elseif hash.sha256(path.join({"input/dist", relative_path})) ~= digest then
    changed[#changed + 1] = relative_path
  end
end

for relative_path in pairs(expected) do
  if not seen[relative_path] then missing[#missing + 1] = relative_path end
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
