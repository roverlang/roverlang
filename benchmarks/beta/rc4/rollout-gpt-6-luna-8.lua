local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "jobs must be an array")

local ids = {}
local by_id = {}
for i, job in ipairs(jobs) do
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and #job.id > 0, "invalid job id")
  assert(type(job.needs) == "table", "invalid dependencies")
  assert(not by_id[job.id], "duplicate job id")
  ids[#ids + 1] = job.id
  by_id[job.id] = job
end
assert(#jobs <= 50, "too many jobs")

for _, job in ipairs(jobs) do
  local seen = {}
  for _, dependency in ipairs(job.needs) do
    assert(type(dependency) == "string", "invalid dependency")
    assert(by_id[dependency], "unknown dependency")
    assert(not seen[dependency], "duplicate dependency")
    seen[dependency] = true
  end
end

table.sort(ids)
local completed = {}
local waves = json.array()

while #ids > 0 do
  local wave = json.array()
  for _, id in ipairs(ids) do
    local ready = true
    for _, dependency in ipairs(by_id[id].needs) do
      if not completed[dependency] then
        ready = false
        break
      end
    end
    if ready then
      wave[#wave + 1] = id
    end
  end
  assert(#wave > 0, "dependency cycle")
  waves[#waves + 1] = wave

  local in_wave = {}
  for _, id in ipairs(wave) do
    completed[id] = true
    in_wave[id] = true
  end
  local remaining = {}
  for _, id in ipairs(ids) do
    if not in_wave[id] then
      remaining[#remaining + 1] = id
    end
  end
  ids = remaining
end

rover.result({waves = waves})
