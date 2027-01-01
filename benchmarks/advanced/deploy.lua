-- One trusted writer owns the deployment directory. The service reads the
-- active pointer on demand. Retain the old tree and never run downloaded code.
local input = rover.input()
local previous = fs.read("site/active")
assert(previous == "stable" and type(input.sha256) == "string")
zip.extract("bundle.zip", "site/candidate", input.sha256)
local staged = fs.read("site/candidate/version")
assert(staged == input.version and staged ~= "", "unexpected build")
fs.write("site/active", "candidate", true)
local ok = pcall(function()
    local response = http.request(input.origin .. "/health", {timeout=2})
    assert(response.status == 200 and json.decode(response.body).version == staged)
end)
if not ok then
    -- A failed restoration must not be reported as a successful rollback.
    fs.write("site/active", previous, true)
    assert(fs.read("site/active") == previous, "rollback failed")
    error("health check failed, previous build restored")
end
rover.result({version=staged})
