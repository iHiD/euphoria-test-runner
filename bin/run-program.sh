#!/usr/bin/env sh

# Synopsis:
# Run the program in a folder once.

# Arguments:
# $1: path to the folder that holds the program, with main.ex as its entry file

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES are the paths of two named pipes, set by the caller.
# The program inherits them, and its library uses them to talk to the caller.
# WORLDS_LINE_LIMIT is the number of lines to report before the tracer stops (10000 if unset).

# Output:
# The program's output, error output and exit code.

# Example:
# INTEROP_CALLS=/tmp/calls INTEROP_REPLIES=/tmp/replies ./bin/run-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/run-program.sh path/to/program/folder/" >&2
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' >&9
fi

runner_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$1" || exit 1

# eui writes each error to ex.err, so an old one must not be read as this run's.
if [ -e ex.err ]; then
    rm ex.err
fi

# -batch stops eui waiting for the Enter key after an error.
# run.ex traces main.ex, and -i lets it include main.ex from this folder.
eui-worlds -batch -i "$(pwd)" "${runner_dir}/program/run.ex"
status=$?

# eui has written the error and its stack to ex.err, and this script sends them.
if [ "${status}" -ne 0 ] && [ -n "${INTEROP_CALLS:-}" ] && [ -e ex.err ]; then
    awk -f "${runner_dir}/program/errors.awk" ex.err >&9
fi
exit "${status}"
