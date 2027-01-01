local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for i, record in ipairs(manifest) do
  if type(record) ~= "table" or type(record.path) ~= "string" or type(record.sha256) ~= "string" then
    error("invalid manifest record")
  end

  local relative_path = record.path
  if relative_path == "" or relative_path:find("[\\:]") or not regex.is_match("^[0-9a-f]{64}$", record.sha256) then
    error("invalid manifest record")
  end

  for segment in relative_path:gmatch("[^/]+") do
    if segment == "." or segment == ".." then error("invalid manifest path") end
  end
  if relative_path:sub(1, 1) == "/" or relative_path:sub(-1) == "/" or relative_path:find("//", 1, true) then
    error("invalid manifest path")
  end

  if expected[relative_path] ~= nil then error("duplicate manifest path") end
  expected[relative_path] = record.sha256
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
local seen = {}
local files = fs.walk("input/dist")

for _, relative_path in ipairs(files) do
  local info = fs.stat(path.join({"input/dist", relative_path}))
  if info.kind == "file" then
    seen[relative_path] = true
    local digest = expected[relative_path]
    if digest == nil then
      unexpected[#unexpected + 1] = relative_path
    elseif hash.sha256(path.join({"input/dist", relative_path})) ~= digest then
      changed[#changed + 1] = relative_path
    end
  end
end

for relative_path, _ in pairs(expected) do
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
