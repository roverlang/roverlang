local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
for i = 1, #jobs do
  local job = jobs[i]
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and #job.id > 0, "invalid job id")
  assert(type(job.needs) == "table", "invalid dependencies")
  assert(by_id[job.id] == nil, "duplicate job id")
  by_id[job.id] = job
end

for i = 1, #jobs do
  local seen = {}
  for j = 1, #jobs[i].needs do
    local dependency = jobs[i].needs[j]
    assert(type(dependency) == "string", "invalid dependency")
    assert(by_id[dependency] ~= nil, "unknown dependency")
    assert(not seen[dependency], "duplicate dependency")
    seen[dependency] = true
  end
end

local completed = {}
local waves = json.array()
local count = 0

while count < #jobs do
  local wave = {}
  for i = 1, #jobs do
    local job = jobs[i]
    if not completed[job.id] then
      local ready = true
      for j = 1, #job.needs do
        if not completed[job.needs[j]] then
          ready = false
          break
        end
      end
      if ready then
        wave[#wave + 1] = job.id
      end
    end
  end

  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  for i = 1, #wave do
    completed[wave[i]] = true
    count = count + 1
  end
  waves[#waves + 1] = wave
end

rover.result({waves = waves})
