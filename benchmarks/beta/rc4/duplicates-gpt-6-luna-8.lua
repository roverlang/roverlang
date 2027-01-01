local request = rover.input()

if type(request) ~= "table"
  or type(request.max_files) ~= "number"
  or request.max_files % 1 ~= 0
  or request.max_files < 0
  or request.max_files > 100 then
  error("invalid max_files")
end

local files = fs.glob("**", "input/uploads")
if #files > request.max_files then
  error("file limit exceeded")
end

table.sort(files)

local by_hash = {}
for _, relative_path in ipairs(files) do
  local digest = hash.sha256(path.join({"input/uploads", relative_path}))
  if by_hash[digest] == nil then
    by_hash[digest] = json.array()
  end
  table.insert(by_hash[digest], relative_path)
end

local groups = json.array()
local redundant = 0

for _, names in pairs(by_hash) do
  if #names > 1 then
    table.sort(names)
    table.insert(groups, names)
    redundant = redundant + #names - 1
  end
end

table.sort(groups, function(a, b)
  return a[1] < b[1]
end)

rover.result({groups = groups, redundant = redundant})
