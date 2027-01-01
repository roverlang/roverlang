# Latency budget audit

Read input/timings.csv with the exact two-column header service,ms. Use CSV quoting rules. Up to 500 records. Service is a nonempty string, ms is a string of one or more ASCII decimal digits with numeric value at most 1000000. Leading zeros are allowed. Workflow input supplies budget_ms, an integer in the same range (0 to 1000000). Reject malformed rows, invalid header, numbers, empty service, or invalid budget.

For each service compute the nearest-rank 95th percentile (sort numerically, choose 1-based position ceil(95 * count / 100)). Return {"slow":[{"service":"a","p95":200}],"samples":4}. Include only services with p95 strictly above budget, sorted by ascending service name in UTF-8 byte order. Count every record excluding the header. Header alone is valid. Only read access to input.
