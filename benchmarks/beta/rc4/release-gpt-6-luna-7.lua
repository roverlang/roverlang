local manifest = json.read("input/manifest.json")
if type(manifest) ~= "table" then error("invalid manifest") end

local expected = {}
for _, record in ipairs(manifest) do
  if type(record) ~= "table"
    or type(record.path) ~= "string"
    or type(record.sha256) ~= "string"
    or record.path == ""
    or record.path:find("\\", 1, true)
    or record.path:find(":", 1, true)
    or not record.sha256:match("^[0-9a-f][0-9a-f]+$")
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

local actual = {}
for _, relative_path in ipairs(fs.walk("input/dist")) do
  local full_path = path.join({"input/dist", relative_path})
  if fs.stat(full_path).kind == "file" then
    actual[relative_path] = hash.sha256(full_path)
  end
end

local missing, changed, unexpected = json.array(), json.array(), json.array()
for relative_path, digest in pairs(expected) do
  if not actual[relative_path] then
    missing[#missing + 1] = relative_path
  elseif actual[relative_path] ~= digest then
    changed[#changed + 1] = relative_path
  end
end
for relative_path in pairs(actual) do
  if not expected[relative_path] then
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
