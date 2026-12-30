#!/usr/bin/env bash

# Synopsis:
# Test bin/run-program.sh by running the programs in program-tests with a
# stand-in for the caller on the other end of the two named pipes.

# Output:
# One line per test, and the differences for each test that fails.

# Example:
# ./bin/run-program-tests.sh

set -uo pipefail

# bin/run-program.sh sends this line before the program starts.
launched=$'@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n'
exit_code=0

# Runs the program in program-tests/${program} (maze unless set), answers each
# call with the next argument (or "ok" once they run out), and compares the
# calls, the output and the exit code.
function check {
  local name="${1}" expected_calls="${2}" expected_output="${3}" expected_exit_code="${4}"
  shift 4
  local work_dir line calls="" output actual_exit_code
  work_dir="$(mktemp -d)"
  cp -r "program-tests/${program:-maze}" "${work_dir}/program"
  if [[ "${program:-maze}" != maze ]]; then
    cp program-tests/maze/interop.e program-tests/maze/maze.e "${work_dir}/program/"
  fi
  mkfifo "${work_dir}/calls" "${work_dir}/replies"

  INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
    bin/run-program.sh "${work_dir}/program" > "${work_dir}/output" 2>&1 &
  local pid=$!

  exec 3< "${work_dir}/calls" 4> "${work_dir}/replies"
  while IFS= read -r line <&3; do
    calls+="${line}"$'\n'
    [[ "${line}" == @* ]] && continue
    printf '%b\n' "${1:-ok}" >&4
    shift || true
  done
  exec 3<&- 4>&-

  wait "${pid}"
  actual_exit_code=$?
  output="$(cat "${work_dir}/output")"
  output="${output//${work_dir}\/program\//}"

  if [[ "${calls}" == "${expected_calls}" && "${output}" == "${expected_output}" && "${actual_exit_code}" == "${expected_exit_code}" ]]; then
    echo "${name}: passed"
  else
    echo "${name}: failed"
    echo "calls: expected $(printf '%q' "${expected_calls}"), got $(printf '%q' "${calls}")"
    echo "output: expected $(printf '%q' "${expected_output}"), got $(printf '%q' "${output}")"
    echo "exit code: expected ${expected_exit_code}, got ${actual_exit_code}"
    exit_code=1
  fi
}

check "calls carry their lines and replies reach the program" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t5\nturn_left\t5\n@line_started\t10\n@stdout_written\t10\tfinished\\n\n@line_started\t11\n' "" 3 \
  'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n@line_started\t4\ncan_move\t4\n@line_started\t7\nturn_right\t7\n@line_started\t10\n@stdout_written\t10\tfinished\\n\n@line_started\t11\n' "" 3 \
  'ok' 'ok' 'ok\tfalse' 'ok'

check "an error reply stops the program with exit code 1" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n' "" 1 \
  'ok' 'error\tYou walked into a wall'

check "a done reply stops the program with exit code 0" \
  "${launched}"$'program_started\t0\n@line_started\t3\nmove\t3\n' "" 0 \
  'ok' 'done'

# A variable set from a function's result names the caller's line, after the
# function's lines. A loop's end goes back to the loop's first line.
program=lines check "lines report the variables they change" \
  "${launched}"$'program_started\t0\n@line_started\t10\n@variable_changed\t3\tsteps\t2\n@line_started\t4\n@variable_changed\t4\tstep\t1\n@line_started\t5\nmove\t5\n@line_started\t4\n@variable_changed\t4\tstep\t2\n@line_started\t5\nmove\t5\n@line_started\t4\n@line_started\t7\n@variable_changed\t10\ttotal\t2\n@line_started\t11\nmove\t11\nmove\t11\n@line_started\t12\n@variable_changed\t12\tnames\t{"a", "b"}\n@line_started\t13\n@variable_changed\t13\tnames\t{"a", "b", "c"}\n@line_started\t14\n@line_started\t15\n@variable_changed\t15\ttotal\t3\n@line_started\t14\n@line_started\t15\n@variable_changed\t15\ttotal\t4\n@line_started\t14\n' "" 0

WORLDS_LINE_LIMIT=3 program=lines check "the tracer stops at the line limit and the program carries on" \
  "${launched}"$'program_started\t0\n@line_started\t10\n@variable_changed\t3\tsteps\t2\n@line_started\t4\n@variable_changed\t4\tstep\t1\n@line_started\t5\nmove\t5\n@lines_stopped\t4\nmove\t5\nmove\t11\nmove\t11\n' "" 0

# Each print is sent with the line that printed it, in place of the print.
program=prints check "prints are sent with their lines" \
  "${launched}"$'program_started\t0\n@line_started\t7\n@stdout_written\t7\tstart\\n\n@line_started\t8\nmove\t8\n@line_started\t9\n@variable_changed\t3\tsteps\t1\n@line_started\t4\n@stdout_written\t4\twalked 1\\n\n@line_started\t10\n@stdout_written\t10\t{1,{97,98}}\n@line_started\t11\n@stdout_written\t11\tx\n@line_started\t12\n@stdout_written\t12\ttab\\there\\n\n' "" 0

# A run-time error names the line in main.ex, and each frame of the stack.
program=runtime-error check "a run-time error is sent with its stack" \
  "${launched}"$'program_started\t0\n@line_started\t10\nmove\t10\n@line_started\t11\n@variable_changed\t3\ts\t{1, 2}\n@variable_changed\t3\ti\t9\n@line_started\t4\n@line_started\t7\n@error_raised\truntime\t7\t\tsubscript value 9 is out of bounds, reading from a sequence of length 2 - in subscript #1 of \'s\'\n@error_frame_added\t7\tmain.ex\tpick\n@error_frame_added\t11\tmain.ex\t\n' \
  $'\nmain.ex:7 in function pick() \nsubscript value 9 is out of bounds, reading from a sequence of length 2 - in subscript #1 of \'s\' \n\n... called from main.ex:11 \n\n--> See ex.err ' 1

# A program that fails to compile never opens the pipes, so nothing serves them,
# and the calls go to a plain file.
function check_compile_error {
  local name="${1}" program="${2}" expected_output="${3}" expected_calls="${4}"
  local work_dir output actual_exit_code calls
  work_dir="$(mktemp -d)"
  cp -r "program-tests/${program}" "${work_dir}/program"
  output="$(INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
    bin/run-program.sh "${work_dir}/program" 2>&1)"
  actual_exit_code=$?
  calls="$(cat "${work_dir}/calls")"
  # eui names the file with or without its folder, depending on where the folder is.
  output="${output/#${work_dir}\/program\//}"
  if [[ "${output}" == "${expected_output}" && "${calls}" == "${launched}${expected_calls}" && "${actual_exit_code}" == 1 ]]; then
    echo "${name}: passed"
  else
    echo "${name}: failed"
    echo "output: expected $(printf '%q' "${expected_output}"), got $(printf '%q' "${output}")"
    echo "calls: expected $(printf '%q' "${launched}${expected_calls}"), got $(printf '%q' "${calls}")"
    echo "exit code: expected 1, got ${actual_exit_code}"
    exit_code=1
  fi
}

check_compile_error "a syntax error names its line and runs nothing" syntax-error \
  $'main.ex:5\n<0135>:: Syntax error - expected to see an expression, not \'end\'\nend if\n   ^' \
  $'@error_raised\tsyntax\t5\t\tSyntax error - expected to see an expression, not \'end\'\tfile\tmain.ex\tstart_column\t1\traw\tmain.ex:5\\n<0135>:: Syntax error - expected to see an expression, not \'end\'\\nend if\\n   ^'

check_compile_error "an undeclared name is a compile error on its line" compile-error \
  $'main.ex:2\n<0074>:: Errors resolving the following references:\n\t\'total\' (main.ex:2) has not been declared.\n\ntotal = 2\n      ^' \
  $'@error_raised\tcompile\t2\t\tErrors resolving the following references:\\n\'total\' (main.ex:2) has not been declared.\tfile\tmain.ex\traw\tmain.ex:2\\n<0074>:: Errors resolving the following references:\\n\\t\'total\' (main.ex:2) has not been declared.\\ntotal = 2\\n      ^'

exit ${exit_code}
