local request = rover.input()

if type(request) ~= "table"
  or type(request.max_files) ~= "number"
  or request.max_files ~= math.floor(request.max_files)
  or request.max_files < 0
  or request.max_files > 100 then
  error("invalid max_files")
end

local files = fs.walk("input/uploads")
local names = json.array()

for _, relative_path in ipairs(files) do
  local full_path = path.join({"input/uploads", relative_path})
  local stat = fs.stat(full_path)
  if stat.kind == "file" then
    names[#names + 1] = relative_path
  end
end

if #names > request.max_files then
  error("file limit exceeded")
end

local by_hash = {}
for _, relative_path in ipairs(names) do
  local digest = hash.sha256(path.join({"input/uploads", relative_path}))
  if by_hash[digest] == nil then
    by_hash[digest] = json.array()
  end
  by_hash[digest][#by_hash[digest] + 1] = relative_path
end

local groups = json.array()
local redundant = 0

for _, group in pairs(by_hash) do
  if #group > 1 then
    table.sort(group)
    groups[#groups + 1] = group
    redundant = redundant + #group - 1
  end
end

table.sort(groups, function(a, b)
  return a[1] < b[1]
end)

rover.result({groups = groups, redundant = redundant})
