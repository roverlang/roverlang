-- Supply the expected digest through a separate trusted channel. Extraction
-- verifies the bytes it actually opens, even if the file changed on disk.
local origin = assert(env.get("ROVER_ORIGIN"))
local expected = assert(env.get("ROVER_SHA256"))
http.download(origin .. "/bundle.zip", "bundle.zip")
local bytes = zip.extract("bundle.zip", "unpacked", expected)

-- Create fresh archives from the validated tree. The following self-checks
-- test the local round trip. They do not authenticate the original sender.
zip.create("unpacked", "copy.zip")
tar.create("unpacked", "copy.tar")
gzip.compress("copy.tar", "copy.tar.gz")
gzip.decompress("copy.tar.gz", "restored.tar")
hash.verify("restored.tar", hash.sha256("copy.tar"))
assert(tar.extract("restored.tar", "restored") == bytes)
print(bytes)
