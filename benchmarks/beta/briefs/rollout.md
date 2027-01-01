# Deployment waves

Read input/jobs.json, a JSON array of at most 50 jobs. Each job has a unique nonempty string id and a needs array of distinct prerequisite IDs. Reject unknown dependencies, repeated job IDs, duplicate prerequisites or cycles. The empty job list is valid.

Return {"waves":[["api","web"],["health"]]} with each job once in its earliest possible wave. All prerequisites must have finished in earlier waves. Sort each wave by ascending UTF-8 bytes. No writes or processes. Only read access to input.
