local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" or #manifest == nil then
  error("invalid manifest")
end

local expected = {}
for i = 1, #manifest do
  local record = manifest[i]
  if type(record) ~= "table"
      or type(record.path) ~= "string"
      or type(record.sha256) ~= "string"
      or not record.sha256:match("^[0-9a-f]+$")
      or #record.sha256 ~= 64 then
    error("invalid manifest")
  end

  local relative_path = record.path
  if relative_path == ""
      or relative_path:find("\\", 1, true)
      or relative_path:find(":", 1, true) then
    error("invalid manifest")
  end

  for segment in (relative_path .. "/"):gmatch("(.-)/") do
    if segment == "" or segment == "." or segment == ".." then
      error("invalid manifest")
    end
  end

  if expected[relative_path] ~= nil then
    error("invalid manifest")
  end
  expected[relative_path] = record.sha256
end

local actual = {}
local entries = fs.walk("input/dist")
for i = 1, #entries do
  local relative_path = entries[i]
  local full_path = path.join({"input/dist", relative_path})
  local stat = fs.stat(full_path)
  if stat.kind == "file" then
    actual[relative_path] = hash.sha256(full_path)
  end
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()

for relative_path, digest in pairs(expected) do
  local actual_digest = actual[relative_path]
  if actual_digest == nil then
    missing[#missing + 1] = relative_path
  elseif actual_digest ~= digest then
    changed[#changed + 1] = relative_path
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
