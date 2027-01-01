-- Maintain the triage queue for one issue. Never overwrite existing labels.
-- A lost POST response is ambiguous. Re-read state on a new run before retrying.
local input = rover.input()
assert(input.repo:match("^[%w_.-]+/[%w_.-]+$") and math.type(input.number) == "integer" and input.number > 0)
for part in input.repo:gmatch("[^/]+") do assert(part ~= "." and part ~= "..") end
local url = input.origin .. "/repos/" .. input.repo .. "/issues/" .. input.number
local reply = http.request(url, {timeout=2})
assert(reply.status == 200, "issue unavailable")
local issue = json.decode(reply.body)
assert(issue.number == input.number and (issue.state == "open" or issue.state == "closed"))
assert(json.encode(issue.labels):sub(1,1) == "[")
local pending = issue.state == "open" and not issue.pull_request
for _, label in ipairs(issue.labels) do
    assert(type(label.name) == "string")
    if label.name == "triage" then pending = false end
end
if pending and input.apply == true then
    local response = http.request(url .. "/labels", {method="POST", timeout=2,
        headers={["Content-Type"]="application/json"}, body=json.encode({labels={"triage"}})})
    assert(response.status == 200, "label update failed")
    local found = false
    for _, label in ipairs(json.decode(response.body)) do
        if label.name == "triage" then found = true end
    end
    assert(found, "label missing from response")
end
rover.result({status=pending and (input.apply == true and "labeled" or "planned") or "skipped"})
