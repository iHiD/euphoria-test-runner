# Reads the ex.err that eui writes when a program fails, and prints the error as
# @error_raised, with @error_frame_added for each frame of a run-time error.
#
# A compile error looks like this, with a caret under the end of the token:
#
#   /path/main.ex:5
#   <0135>:: Syntax error - expected to see an expression, not 'end'
#   end if
#      ^
#
# A run-time error names the routine, then the message, the routine's variables
# and each caller:
#
#   /path/main.ex:5 in function pick()
#   subscript value 4 is out of bounds, reading from a sequence of length 2
#       s = {1,2}
#   ... called from /path/main.ex:9

function escape(s) {
    gsub(/\\/, "\\\\", s)
    gsub(/\t/, "\\t", s)
    gsub(/\r/, "\\r", s)
    gsub(/\n/, "\\n", s)
    return s
}

function trim(s) {
    sub(/^[ \t]+/, "", s)
    sub(/[ \t]+$/, "", s)
    return s
}

# Splits "/path/main.ex:3 in function double()" into frame_file, frame_line and frame_routine.
function read_frame(text) {
    frame_routine = ""
    if (match(text, / in (function|procedure|type) [^ (]+/)) {
        frame_routine = substr(text, RSTART, RLENGTH)
        sub(/.* /, "", frame_routine)
        text = substr(text, 1, RSTART - 1)
    }
    text = trim(text)
    frame_line = ""
    if (match(text, /:[0-9]+$/)) {
        frame_line = substr(text, RSTART + 1) + 0
        text = substr(text, 1, RSTART - 1)
    }
    frame_file = text
    sub(/.*\//, "", frame_file)
}

{ lines[NR] = $0 }

END {
    if (NR < 2) exit
    if (lines[2] ~ /^<[0-9]+>:: /) compile_error()
    else runtime_error()
}

function compile_error(    caret, last, message, raw, i, kind, line, column, source) {
    caret = 0
    for (i = 3; i <= NR; i++) {
        if (lines[i] ~ /^[ \t]*\^[ \t]*$/) { caret = i; break }
    }
    last = caret ? caret - 2 : NR

    message = lines[2]
    sub(/^<[0-9]+>:: /, "", message)
    raw = lines[2]
    for (i = 3; i <= last; i++) {
        if (lines[i] == "" || lines[i] ~ /^--- Defined Words/) break
        message = message "\n" trim(lines[i])
        raw = raw "\n" lines[i]
    }
    if (caret) raw = raw "\n" lines[caret - 1] "\n" lines[caret]

    kind = message ~ /^Syntax error/ ? "syntax" : "compile"

    read_frame(lines[1])
    line = frame_line
    raw = frame_file (line != "" ? ":" line : "") "\n" raw

    column = ""
    if (caret) {
        column = index(lines[caret], "^")
        source = lines[caret - 1]
        while (column > 1 && substr(source, column - 1, 1) ~ /[A-Za-z0-9_]/) column--
    }

    # "Errors resolving the following references" names each one with its line,
    # and the first is the earliest.
    # The caret is after the last name, so the column is left out.
    if (match(message, /\(main\.ex:[0-9]+\)/)) {
        line = substr(message, RSTART + 9, RLENGTH - 10) + 0
        column = ""
    }

    if (frame_file != "main.ex") line = ""

    event = "@error_raised\t" kind "\t" line "\t\t" escape(message) "\tfile\t" escape(frame_file)
    if (column != "") event = event "\tstart_column\t" column
    print event "\traw\t" escape(raw)
}

function runtime_error(    message, i, count, line, f) {
    message = trim(lines[2])
    for (i = 3; i <= NR && lines[i] != "" && lines[i] !~ /^[ \t]/; i++) {
        message = message "\n" trim(lines[i])
    }

    count = 0
    read_frame(lines[1])
    files[++count] = frame_file; numbers[count] = frame_line; routines[count] = frame_routine
    for (; i <= NR; i++) {
        if (lines[i] ~ /^Public & Export & Global & Local Variables/) break
        if (lines[i] ~ /^\.\.\. called from /) {
            read_frame(substr(lines[i], 17))
            files[++count] = frame_file; numbers[count] = frame_line; routines[count] = frame_routine
        }
    }

    line = ""
    for (f = 1; f <= count; f++) {
        if (files[f] == "main.ex") { line = numbers[f]; break }
    }

    print "@error_raised\truntime\t" line "\t\t" escape(message)
    for (f = 1; f <= count; f++) {
        print "@error_frame_added\t" numbers[f] "\t" escape(files[f]) "\t" escape(routines[f])
    }
}
