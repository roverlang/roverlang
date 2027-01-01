local function is_array(value)
  if type(value) ~= "table" or value == json.null then
    return false
  end
  if #value == 0 then
    return next(value) == nil and json.encode(value) == "[]"
  end
  for key in pairs(value) do
    if type(key) ~= "number" or key < 1 or key > #value or key % 1 ~= 0 then
      return false
    end
  end
  return true
end

local function byte_less(left, right)
  for i = 1, math.min(#left, #right) do
    local a, b = left:byte(i), right:byte(i)
    if a ~= b then
      return a < b
    end
  end
  return #left < #right
end

local ok, jobs = pcall(json.read, "input/jobs.json")
if not ok or not is_array(jobs) or #jobs > 50 then
  error("invalid job list", 0)
end

local by_id = {}
local ids = {}
for i = 1, #jobs do
  local job = jobs[i]
  if type(job) ~= "table" or job == json.null
      or type(job.id) ~= "string" or job.id == ""
      or not is_array(job.needs) then
    error("invalid job", 0)
  end
  if by_id[job.id] then
    error("duplicate job ID", 0)
  end
  by_id[job.id] = job
  ids[#ids + 1] = job.id
end

for i = 1, #jobs do
  local seen = {}
  local needs = jobs[i].needs
  for j = 1, #needs do
    local prerequisite = needs[j]
    if type(prerequisite) ~= "string" or not by_id[prerequisite] then
      error("unknown prerequisite", 0)
    end
    if seen[prerequisite] then
      error("duplicate prerequisite", 0)
    end
    seen[prerequisite] = true
  end
end

table.sort(ids, byte_less)
local waves = json.array()
local finished = {}
local remaining = #ids

while remaining > 0 do
  local wave = json.array()
  for _, id in ipairs(ids) do
    if not finished[id] then
      local ready = true
      for _, prerequisite in ipairs(by_id[id].needs) do
        if not finished[prerequisite] then
          ready = false
          break
        end
      end
      if ready then
        wave[#wave + 1] = id
      end
    end
  end
  if #wave == 0 then
    error("dependency cycle", 0)
  end
  for _, id in ipairs(wave) do
    finished[id] = true
  end
  waves[#waves + 1] = wave
  remaining = remaining - #wave
end

rover.result({waves = waves})
