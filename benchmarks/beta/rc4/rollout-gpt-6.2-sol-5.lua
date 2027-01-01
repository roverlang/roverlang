local function read_jobs()
    return json.read("input/jobs.json")
end

local function is_array(value)
    if type(value) ~= "table" or value == json.null then
        return false
    end
    local key = next(value)
    if key == nil then
        return json.encode(value) == "[]"
    end
    return type(key) == "number"
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

rover.input()

local ok, jobs = pcall(read_jobs)
if not ok then
    error("cannot read jobs", 0)
end
if not is_array(jobs) or #jobs > 50 then
    error("invalid job list", 0)
end

local jobs_by_id = {}
local ids = {}
for _, job in ipairs(jobs) do
    if type(job) ~= "table" or job == json.null
        or type(job.id) ~= "string" or job.id == ""
        or not is_array(job.needs) then
        error("invalid job", 0)
    end
    if jobs_by_id[job.id] then
        error("duplicate job ID", 0)
    end
    jobs_by_id[job.id] = job
    ids[#ids + 1] = job.id
end

local remaining = {}
local dependents = {}
for _, id in ipairs(ids) do
    dependents[id] = {}
end
for _, id in ipairs(ids) do
    local needs = jobs_by_id[id].needs
    local seen = {}
    remaining[id] = #needs
    for _, prerequisite in ipairs(needs) do
        if type(prerequisite) ~= "string" or not jobs_by_id[prerequisite] then
            error("unknown or invalid prerequisite", 0)
        end
        if seen[prerequisite] then
            error("duplicate prerequisite", 0)
        end
        seen[prerequisite] = true
        local list = dependents[prerequisite]
        list[#list + 1] = id
    end
end

table.sort(ids, byte_less)
local waves = json.array()
local scheduled = 0

while scheduled < #ids do
    local wave = json.array()
    for _, id in ipairs(ids) do
        if remaining[id] == 0 then
            wave[#wave + 1] = id
        end
    end
    if #wave == 0 then
        error("dependency cycle", 0)
    end

    for _, id in ipairs(wave) do
        remaining[id] = nil
        for _, dependent in ipairs(dependents[id]) do
            remaining[dependent] = remaining[dependent] - 1
        end
    end
    waves[#waves + 1] = wave
    scheduled = scheduled + #wave
end

rover.result({waves = waves})
