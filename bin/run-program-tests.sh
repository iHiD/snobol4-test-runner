#!/usr/bin/env sh

# Synopsis:
# Test bin/run-program.sh by running the programs in program-tests with a
# stand-in for the caller on the other end of the two named pipes.

# Output:
# One line per test, and the differences for each test that fails.

# Example:
# ./bin/run-program-tests.sh

exit_code=0
tab=$(printf '\t')

report() {
    if [ "$3" != "$4" ]; then
        echo "$1: failed"
        echo "$2: expected '$3', got '$4'"
        exit_code=1
        return 1
    fi
}

# check <name> <program> <expected calls> <expected output> <expected exit code> [<reply>...]
# Runs the program, answers each call with the next reply (or "ok" once they
# run out), and compares the calls, the output and the exit code.
check() {
    name="$1"
    program="$2"
    expected_calls="$3"
    expected_output="$4"
    expected_exit_code="$5"
    shift 5

    pipe_dir=$(mktemp -d)
    mkfifo "${pipe_dir}/calls" "${pipe_dir}/replies"

    # Both pipes stay open here, so a program that never opens them still ends.
    exec 3<> "${pipe_dir}/calls" 4<> "${pipe_dir}/replies"
    (
        INTEROP_CALLS="${pipe_dir}/calls" INTEROP_REPLIES="${pipe_dir}/replies" \
            bin/run-program.sh "program-tests/${program}" > "${pipe_dir}/output" 2>&1
        echo "$?" > "${pipe_dir}/exit_code"
        echo "@ended" > "${pipe_dir}/calls"
    ) &

    calls=""
    while IFS= read -r line <&3; do
        [ "${line}" = "@ended" ] && break
        calls="${calls}${line};"
        case "${line}" in @*) continue ;; esac
        echo "${1:-ok}" >&4
        [ "$#" -gt 0 ] && shift
    done
    exec 3<&- 4<&-
    wait

    report "${name}" "calls" "${expected_calls}" "${calls}" &&
        report "${name}" "output" "${expected_output}" "$(cat "${pipe_dir}/output")" &&
        report "${name}" "exit code" "${expected_exit_code}" "$(cat "${pipe_dir}/exit_code")" &&
        echo "${name}: passed"
    rm -r "${pipe_dir}"
}

launched="@launched${tab}tests.results_per_test${tab}programs.stdout${tab}programs.structured_errors;"
started="${launched}program_started${tab}0;"

check "calls carry their lines and replies reach the program" maze \
    "${started}move${tab}6;can_move${tab}7;turn_left${tab}8;move${tab}4;move${tab}4;" "finished" 3 \
    "ok" "ok" "ok${tab}true"

check "a false reply takes the other branch" maze \
    "${started}move${tab}6;can_move${tab}7;turn_right${tab}9;move${tab}4;move${tab}4;" "finished" 3 \
    "ok" "ok" "ok${tab}false"

check "an error reply stops the program with exit code 1" maze \
    "${started}move${tab}6;" "" 1 \
    "ok" "error${tab}You walked into a wall"

check "a done reply stops the program with exit code 0" maze \
    "${started}move${tab}6;" "" 0 \
    "ok" "done"

check "a syntax error is sent on its own line, and the program makes no calls" syntax-error \
    "${launched}@error_raised${tab}syntax${tab}3${tab}${tab}Erroneous or missing break character${tab}file${tab}main.sno;" \
    "                move()
        ^
main.sno:4: *** Erroneous or missing break character

ERRORS DETECTED IN SOURCE PROGRAM" 1

check "a label defined twice is a compile error with its column" label-twice \
    "${launched}@error_raised${tab}compile${tab}3${tab}${tab}Previously defined label${tab}file${tab}main.sno${tab}start_column${tab}5;" \
    "        step    move()
            ^
main.sno:3: *** Previously defined label

ERRORS DETECTED IN SOURCE PROGRAM" 1

check "a runtime error is sent with a frame for each function that was running" runtime-error \
    "${started}move${tab}8;@error_raised${tab}runtime${tab}6${tab}Error 1${tab}Illegal data type${tab}file${tab}main.sno;@error_frame_added${tab}6${tab}main.sno${tab}Total;@error_frame_added${tab}10${tab}main.sno${tab};" \
    "main.sno:6: Error 1 in statement 113 at level 1
Illegal data type" 1

exit ${exit_code}
