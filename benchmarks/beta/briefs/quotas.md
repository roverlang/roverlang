# Team storage quota review

Read input/quotas.json, a JSON array of {team,limit} records, and input/usage.json, a JSON array of {team,bytes} records. Team names are nonempty strings. Limits and bytes must be integers between 0 and 1000000000 inclusive. Up to 200 rows per file. Reject duplicate quota teams, usage for an unknown team, invalid names or invalid numbers. Repeated usage rows are additive.

Return {"over":[{"team":"ops","excess":12}],"total_bytes":112}. Include only teams strictly over their own limit, ordered by largest excess then ascending team name (UTF-8 byte order). Total bytes includes all usage. Empty arrays are valid. Only read access to input.
