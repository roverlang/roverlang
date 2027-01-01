local jobs = json.read("input/jobs.json")

local function fail()
  error("invalid jobs input")
end

if type(jobs) ~= "table" or jobs == json.null then
  fail()
end

local count = #jobs
if count > 50 then
  fail()
end
for key in pairs(jobs) do
  if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
    fail()
  end
end

local by_id = {}
local deps = {}

for i = 1, count do
  local job = jobs[i]
  if type(job) ~= "table" or job == json.null then
    fail()
  end

  local id = job.id
  if type(id) ~= "string" or id == "" or by_id[id] then
    fail()
  end

  local needs = job.needs
  if type(needs) ~= "table" or needs == json.null then
    fail()
  end
  local n = #needs
  for key in pairs(needs) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > n then
      fail()
    end
  end

  by_id[id] = true
  deps[id] = needs
end

local remaining = {}
for id, needs in pairs(deps) do
  local seen = {}
  for i = 1, #needs do
    local dependency = needs[i]
    if type(dependency) ~= "string" or not by_id[dependency] or seen[dependency] then
      fail()
    end
    seen[dependency] = true
  end
  remaining[id] = #needs
end

local completed = {}
local waves = json.array()
local done = 0

while done < count do
  local wave = json.array()
  for id, needed in pairs(remaining) do
    if needed == 0 and not completed[id] then
      wave[#wave + 1] = id
    end
  end

  if #wave == 0 then
    fail()
  end

  table.sort(wave)
  waves[#waves + 1] = wave

  for i = 1, #wave do
    completed[wave[i]] = true
    done = done + 1
  end

  for id, needs in pairs(deps) do
    if not completed[id] then
      local needed = 0
      for i = 1, #needs do
        if not completed[needs[i]] then
          needed = needed + 1
        end
      end
      remaining[id] = needed
    end
  end
end

rover.result({waves = waves})
