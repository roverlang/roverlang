local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "jobs must be an array")

local function is_array(value)
  if type(value) ~= "table" then return false end
  local count, maximum = 0, 0
  for key in pairs(value) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
    count = count + 1
    if key > maximum then maximum = key end
  end
  return count == maximum
end

assert(is_array(jobs) and #jobs <= 50, "invalid jobs array")

local by_id, needs_by_id = {}, {}
for _, job in ipairs(jobs) do
  assert(type(job) == "table" and type(job.id) == "string" and job.id ~= "", "invalid job")
  assert(not by_id[job.id], "duplicate job id")
  assert(is_array(job.needs), "invalid prerequisites")
  local seen, needs = {}, {}
  for _, dependency in ipairs(job.needs) do
    assert(type(dependency) == "string" and dependency ~= "", "invalid prerequisite")
    assert(not seen[dependency], "duplicate prerequisite")
    seen[dependency] = true
    needs[#needs + 1] = dependency
  end
  by_id[job.id] = true
  needs_by_id[job.id] = needs
end

for id, needs in pairs(needs_by_id) do
  for _, dependency in ipairs(needs) do
    assert(by_id[dependency], "unknown prerequisite")
  end
end

local completed, waves = {}, json.array()
local completed_count = 0

while completed_count < #jobs do
  local wave = {}
  for id, needs in pairs(needs_by_id) do
    if not completed[id] then
      local ready = true
      for _, dependency in ipairs(needs) do
        if not completed[dependency] then
          ready = false
          break
        end
      end
      if ready then wave[#wave + 1] = id end
    end
  end

  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  local output_wave = json.array()
  for _, id in ipairs(wave) do
    output_wave[#output_wave + 1] = id
    completed[id] = true
    completed_count = completed_count + 1
  end
  waves[#waves + 1] = output_wave
end

rover.result({waves = waves})
