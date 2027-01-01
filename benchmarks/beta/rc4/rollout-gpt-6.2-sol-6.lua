local function invalid()
    error("invalid jobs", 0)
end

local function array_length(value)
    if type(value) ~= "table" or value == json.null then
        invalid()
    end

    local length = #value
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            invalid()
        end
        count = count + 1
    end

    if count ~= length or (length == 0 and json.encode(value) ~= "[]") then
        invalid()
    end
    return length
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
    error("cannot read jobs", 0)
end

local job_count = array_length(jobs)
if job_count > 50 then
    invalid()
end

local jobs_by_id = {}
local ids = {}
for index = 1, job_count do
    local job = jobs[index]
    if type(job) ~= "table" or job == json.null then
        invalid()
    end

    local id = job.id
    if type(id) ~= "string" or id == "" or jobs_by_id[id] ~= nil then
        invalid()
    end

    if array_length(job.needs) > job_count then
        invalid()
    end

    jobs_by_id[id] = job
    ids[index] = id
end

for _, id in ipairs(ids) do
    local seen = {}
    for _, prerequisite in ipairs(jobs_by_id[id].needs) do
        if type(prerequisite) ~= "string" or jobs_by_id[prerequisite] == nil
            or seen[prerequisite] then
            invalid()
        end
        seen[prerequisite] = true
    end
end

table.sort(ids, byte_less)

local waves = json.array()
local finished = {}
local remaining = job_count
while remaining > 0 do
    local wave = json.array()
    for _, id in ipairs(ids) do
        if not finished[id] then
            local ready = true
            for _, prerequisite in ipairs(jobs_by_id[id].needs) do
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
    remaining = remaining - #wave
    waves[#waves + 1] = wave
end

rover.result({waves = waves})
