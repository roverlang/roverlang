-- Build a portable report without file, environment or network permissions.
-- Keep identifiers as strings so leading zeroes survive the CSV conversion.
local source = 'id,name,when\r\n001,"雪, East",2024-02-29T01:00:00+01:00\r\n'
local rows = csv.decode(source)
assert(csv.decode(csv.encode(rows))[2][2] == rows[2][2])

local settings = toml.decode('region = "East"')
local rules = yaml.decode('id: "^[0-9]+$"')
local report = json.array()
for i = 2, #rows do
    local id, name, stamp = table.unpack(rows[i])
    assert(regex.is_match(rules.id, id), "invalid identifier")
    if regex.is_match(", " .. settings.region .. "$", name) then
        local label = regex.replace(", .*$", name, "")
        report[#report + 1] = {
            id = id,
            label = label,
            label_base64 = encoding.encode(label, "base64"),
            utc = time.format(time.parse(stamp))
        }
    end
end

print(json.encode(report))
