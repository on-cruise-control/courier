json.execution_time format('%.3fs', Process.clock_gettime(Process::CLOCK_MONOTONIC) - @started_at)
json.timestamp Time.now.utc.strftime('%Y-%m-%dT%H:%M:%S.%6N+00:00')
json.status_code 200
