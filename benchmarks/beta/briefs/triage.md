# On-call incident digest

Read `origin` from workflow input. Fetch JSON using GET `/incidents?page=1`. Pages have `items` and `next`. A next value is the next positive integer page number or JSON null. Follow the supplied number. Reject repeated pages before fetching again and stop with an error if more than ten pages would be needed. Retry a 503 once per page immediately in this fixture. Reject all other non-200 responses and a second 503.

Records contain string `id`, `state` (open or closed) and `severity` (P1, P2 or P3). Later occurrences replace earlier ones, including closures. After reading all pages return `{"open":["A","C"],"pages":2}` with the actual count of successful pages and IDs of open P1 or P2 incidents, ordered by severity then UTF-8 ID. No partial digest on failure. Only the exact loopback origin is granted. Do not print response bodies.
