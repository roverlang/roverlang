rover.input()

local function is_array(value)
    return type(value) == "table" and value ~= json.null
        and (#value > 0 or (next(value) == nil and json.encode(value) == "[]"))
end

local ok, jobs = pcall(json.read, "input/jobs.json")
if not ok then
    error("Unable to read jobs", 0)
end
if not is_array(jobs) or #jobs > 50 then
    error("Invalid job list", 0)
end

local remaining = {}
local dependents = {}
local ready = json.array()

for _, job in ipairs(jobs) do
    if type(job) ~= "table" or job == json.null
        or type(job.id) ~= "string" or job.id == ""
        or not is_array(job.needs) then
        error("Invalid job", 0)
    end
    if remaining[job.id] ~= nil then
        error("Duplicate job ID", 0)
    end

    remaining[job.id] = #job.needs
    dependents[job.id] = {}
    if #job.needs == 0 then
        ready[#ready + 1] = job.id
    end
end

for _, job in ipairs(jobs) do
    local seen = {}
    for _, prerequisite in ipairs(job.needs) do
        if type(prerequisite) ~= "string" or remaining[prerequisite] == nil then
            error("Unknown prerequisite", 0)
        end
        if seen[prerequisite] then
            error("Duplicate prerequisite", 0)
        end

        seen[prerequisite] = true
        local waiting = dependents[prerequisite]
        waiting[#waiting + 1] = job.id
    end
end

local waves = json.array()
local completed = 0

while #ready > 0 do
    table.sort(ready)
    waves[#waves + 1] = ready
    completed = completed + #ready

    local next_wave = json.array()
    for _, id in ipairs(ready) do
        for _, dependent in ipairs(dependents[id]) do
            remaining[dependent] = remaining[dependent] - 1
            if remaining[dependent] == 0 then
                next_wave[#next_wave + 1] = dependent
            end
        end
    end
    ready = next_wave
end

if completed ~= #jobs then
    error("Dependency cycle", 0)
end

rover.result({waves = waves})
