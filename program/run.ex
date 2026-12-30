-- bin/run-program.sh runs this file in place of main.ex.
-- with trace carries into main.ex and every file it includes.
include worlds_stdout.e
include worlds_trace.e
with trace
trace(1)
include main.ex
