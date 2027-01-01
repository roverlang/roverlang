local function array_length(value)
    if type(value) ~= "table" then
        return nil
    end

    local length = #value
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            return nil
        end
        count = count + 1
    end

    if count ~= length or (length == 0 and json.encode(value) ~= "[]") then
        return nil
    end
    return length
end

local function byte_less(left, right)
    for position = 1, math.min(#left, #right) do
        local left_byte = left:byte(position)
        local right_byte = right:byte(position)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local read_ok, jobs = pcall(json.read, "input/jobs.json")
if not read_ok then
    error("Unable to read jobs JSON", 0)
end

local job_count = array_length(jobs)
if job_count == nil or job_count > 50 then
    error("Invalid job list", 0)
end

local remaining = {}
local dependents = {}
local ready = json.array()

for _, job in ipairs(jobs) do
    if type(job) ~= "table" or type(job.id) ~= "string" or job.id == "" then
        error("Invalid job ID", 0)
    end
    if remaining[job.id] ~= nil then
        error("Duplicate job ID", 0)
    end

    local need_count = array_length(job.needs)
    if need_count == nil then
        error("Invalid prerequisites", 0)
    end

    remaining[job.id] = need_count
    dependents[job.id] = {}
    if need_count == 0 then
        ready[#ready + 1] = job.id
    end
end

for _, job in ipairs(jobs) do
    local seen = {}
    for _, prerequisite in ipairs(job.needs) do
        if type(prerequisite) ~= "string" then
            error("Invalid prerequisite ID", 0)
        end
        if remaining[prerequisite] == nil then
            error("Unknown prerequisite", 0)
        end
        if seen[prerequisite] then
            error("Duplicate prerequisite", 0)
        end

        seen[prerequisite] = true
        local followers = dependents[prerequisite]
        followers[#followers + 1] = job.id
    end
end

local waves = json.array()
local scheduled = 0

while #ready > 0 do
    table.sort(ready, byte_less)
    waves[#waves + 1] = ready
    scheduled = scheduled + #ready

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

if scheduled ~= job_count then
    error("Dependency cycle", 0)
end

rover.result({waves = waves})
