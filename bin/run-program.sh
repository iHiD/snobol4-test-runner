#!/usr/bin/env sh

# Synopsis:
# Run a student's program once.
# The caller sets INTEROP_CALLS and INTEROP_REPLIES to the paths of two named
# pipes, and the program's library uses them.

# Arguments:
# $1: path to the directory that holds main.sno

# Environment:
# SNOBOL4: the command that runs CSNOBOL4 (default: snobol4), as in bin/run.sh.

# Output:
# The program's own output, error output and exit code.

# Example:
# ./bin/run-program.sh path/to/program/directory/

if [ -z "$1" ]; then
    echo "usage: ./bin/run-program.sh path/to/program/directory/" >&2
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' >&9
fi

program_files=$(cd "$(dirname "$0")/../program" && pwd)

cd "$1" || exit 1

# -b: no startup banner.
# -n: compile only. If main.sno doesn't compile, program/check.sno sends its first compile error.
if [ -n "${INTEROP_CALLS:-}" ]; then
    # shellcheck disable=SC2086
    if ! native=$(${SNOBOL4:-snobol4} -b -n main.sno 2>&1 > /dev/null); then
        # shellcheck disable=SC2086
        WORLDS_NATIVE="${native}" ${SNOBOL4:-snobol4} -b "${program_files}/check.sno" >&9
        printf '%s\n\n' "${native}" >&2
        exit 1
    fi
fi

# -L: load the print hook, the line tracer and the error handler before main.sno, in that order.
# The line tracer and the error handler each replace DEFINE, and the error handler's DEFINE runs first.
# It tells the line tracer which functions main.sno defines, and passes on their calls.
# The print hook comes first, so neither traces its functions.
# They need the calls pipe, so they are left out without one.
preload=""
[ -n "${INTEROP_CALLS:-}" ] &&
    preload="-L ${program_files}/stdout.sno -L ${program_files}/lines.sno -L ${program_files}/errors.sno"
# shellcheck disable=SC2086
exec ${SNOBOL4:-snobol4} -b ${preload} main.sno
