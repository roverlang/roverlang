local function array_length(value)
    if type(value) ~= "table" then
        return nil
    end

    local length = #value
    if length == 0 then
        if next(value) == nil and json.encode(value) == "[]" then
            return 0
        end
        return nil
    end

    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            return nil
        end
        count = count + 1
    end
    if count == length then
        return length
    end
    return nil
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local ok, jobs = pcall(json.read, "input/jobs.json")
if not ok then
    error("Could not read jobs JSON", 0)
end

local job_count = array_length(jobs)
if job_count == nil or job_count > 50 then
    error("Invalid job list", 0)
end

local by_id = {}
for index = 1, job_count do
    local job = jobs[index]
    if type(job) ~= "table" or type(job.id) ~= "string" or job.id == "" then
        error("Invalid job ID", 0)
    end
    if by_id[job.id] then
        error("Duplicate job ID", 0)
    end

    local prerequisite_count = array_length(job.needs)
    if prerequisite_count == nil then
        error("Invalid prerequisite list", 0)
    end
    by_id[job.id] = {remaining = prerequisite_count, dependents = {}}
end

local ready = json.array()
for index = 1, job_count do
    local job = jobs[index]
    local seen = {}
    for _, prerequisite_id in ipairs(job.needs) do
        if type(prerequisite_id) ~= "string" or not by_id[prerequisite_id] then
            error("Unknown prerequisite", 0)
        end
        if seen[prerequisite_id] then
            error("Duplicate prerequisite", 0)
        end
        seen[prerequisite_id] = true

        local dependents = by_id[prerequisite_id].dependents
        dependents[#dependents + 1] = job.id
    end
    if by_id[job.id].remaining == 0 then
        ready[#ready + 1] = job.id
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
        for _, dependent_id in ipairs(by_id[id].dependents) do
            local dependent = by_id[dependent_id]
            dependent.remaining = dependent.remaining - 1
            if dependent.remaining == 0 then
                next_wave[#next_wave + 1] = dependent_id
            end
        end
    end
    ready = next_wave
end

if scheduled ~= job_count then
    error("Dependency cycle", 0)
end

rover.result({waves = waves})
