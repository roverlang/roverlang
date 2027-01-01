# Maintenance window consolidation

Read input/windows.json, a JSON array with up to 100 planned outages. Each row has a nonempty string service and RFC3339 timestamps start and stop. Reject malformed timestamps, empty service or a stop that does not strictly follow start. Convert instants to Unix milliseconds.

Within each service merge overlapping or touching intervals, including nested intervals and exact duplicates. Return {"windows":[{"service":"a","start":0,"stop":1000}],"total_ms":1000}. Sort by service in ascending UTF-8 byte order then start. Sum merged durations across all services, even when two services overlap. An empty list is valid. Read-only access to input.
