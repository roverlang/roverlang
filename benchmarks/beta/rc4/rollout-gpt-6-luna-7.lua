local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
local order = {}

for i, job in ipairs(jobs) do
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and job.id ~= "", "invalid job id")
  assert(by_id[job.id] == nil, "duplicate job id")
  assert(type(job.needs) == "table", "invalid prerequisites")
  by_id[job.id] = { needs = job.needs, index = i }
  order[#order + 1] = job.id
end

for _, id in ipairs(order) do
  local seen = {}
  for _, dependency in ipairs(by_id[id].needs) do
    assert(type(dependency) == "string", "invalid dependency")
    assert(by_id[dependency] ~= nil, "unknown dependency")
    assert(not seen[dependency], "duplicate dependency")
    seen[dependency] = true
  end
end

local waves = json.array()
local assigned = {}
local remaining = #order

while remaining > 0 do
  local wave = json.array()
  for _, id in ipairs(order) do
    if not assigned[id] then
      local ready = true
      for _, dependency in ipairs(by_id[id].needs) do
        if not assigned[dependency] then
          ready = false
          break
        end
      end
      if ready then
        wave[#wave + 1] = id
      end
    end
  end

  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  for _, id in ipairs(wave) do
    assigned[id] = true
    remaining = remaining - 1
  end
  waves[#waves + 1] = wave
end

rover.result({ waves = waves })
