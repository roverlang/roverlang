-- The host selects both the endpoint and the origin grant. A server error
-- is a completed HTTP exchange, so check the status before decoding JSON.
local origin = assert(env.get("ROVER_ORIGIN"))
local reply = http.request(origin .. "/manifest.json", {
    headers = { Accept = "application/json" },
    timeout = 5,
    max_bytes = 4096
})
assert(reply.status == 200, "manifest unavailable")
local manifest = json.decode(reply.body)
local count = http.download(origin .. "/artifact.bin", "artifact.bin", {
    timeout = 5,
    max_bytes = 8192
})
assert(count == manifest.bytes, "unexpected artifact size")
print(count)
