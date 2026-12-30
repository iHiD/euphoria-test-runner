-- Sends the lines of main.ex that run, and the variables they change, to the calls pipe.
-- bin/run-program.sh runs main.ex through run.ex, which includes this file and then
-- turns tracing on. The interpreter then calls these routines at each traced line and
-- after each assignment, through the debugger interface in euphoria/debug/debug.e.
-- It needs eui-worlds, which the Dockerfile builds with program/euphoria-4.1.0-worlds.patch.
without trace

include euphoria/debug/debug.e
include euphoria/symstruct.e
include std/convert.e
include std/io.e
include std/search.e
include std/text.e

integer events = -1
object calls_path = getenv("INTEROP_CALLS")
if sequence(calls_path) then
    events = open(calls_path, "w")
end if

integer line_limit = 10000
object limit_text = getenv("WORLDS_LINE_LIMIT")
if sequence(limit_text) then
    line_limit = to_integer(limit_text)
end if

integer lines_sent = 0
integer stopped = 0
integer main_file = 0

-- The interpreter's scopes for loop variables, and for a routine's parameters and
-- private variables.
constant SC_LOOP_VAR = 2, SC_PRIVATE = 3

-- Lines that hold only the end of a block. The interpreter traces "end for" and
-- "end while" on each pass of a loop, where the loop goes back to its first line, so
-- those report the loop's first line. Every other end is skipped, such as the
-- "end procedure" that a procedure runs as it returns.
-- An entry is -1 to skip the line, or the line to report in its place.
sequence end_lines = {}

function is_main(sequence name)
    integer start = length(name) - 6
    if start < 1 or not equal(name[start..$], "main.ex") then
        return 0
    end if
    return start = 1 or name[start - 1] = '/'
end function

function first_word(sequence text)
    integer stop = 1
    while stop <= length(text) and not find(text[stop], " \t(") do
        stop += 1
    end while
    return text[1..stop - 1]
end function

procedure read_end_lines(sequence name)
    object lines = read_lines(name)
    if atom(lines) then
        return
    end if
    end_lines = repeat(0, length(lines))
    sequence loops = {}
    for i = 1 to length(lines) do
        sequence text = trim(lines[i])
        sequence word = first_word(text)
        if find(word, {"for", "while", "loop"}) then
            if not match("end " & word, text) then
                loops = append(loops, i)
            end if
        elsif equal(word, "end") then
            end_lines[i] = -1
            sequence block = first_word(trim(text[4..$]))
            if find(block, {"for", "while", "loop"}) and length(loops) then
                end_lines[i] = loops[$]
                loops = loops[1..$ - 1]
            end if
        end if
    end for
end procedure

function escape(sequence text)
    sequence out = ""
    for i = 1 to length(text) do
        integer c = text[i]
        if c = '\\' then
            out &= "\\\\"
        elsif c = '\t' then
            out &= "\\t"
        elsif c = '\n' then
            out &= "\\n"
        elsif c = '\r' then
            out &= "\\r"
        else
            out &= c
        end if
    end for
    return out
end function

function is_text(sequence s)
    if length(s) = 0 then
        return 0
    end if
    for i = 1 to length(s) do
        if not integer(s[i]) or s[i] < 32 or s[i] > 126 then
            if not find(s[i], "\t\n\r") then
                return 0
            end if
        end if
    end for
    return 1
end function

-- Formats a value as a Euphoria literal: 7, 2.5, "abc" or {1, {2, 3}}.
function format(object x)
    if integer(x) then
        return sprintf("%d", x)
    elsif atom(x) then
        return sprintf("%.15g", x)
    elsif is_text(x) then
        sequence out = "\""
        for i = 1 to length(x) do
            if x[i] = '"' then
                out &= "\\\""
            elsif x[i] = '\\' then
                out &= "\\\\"
            elsif x[i] = '\t' then
                out &= "\\t"
            elsif x[i] = '\n' then
                out &= "\\n"
            elsif x[i] = '\r' then
                out &= "\\r"
            else
                out &= x[i]
            end if
        end for
        return out & "\""
    end if
    sequence out = "{"
    for i = 1 to length(x) do
        if i > 1 then
            out &= ", "
        end if
        out &= format(x[i])
    end for
    return out & "}"
end function

-- The interop layer writes world calls through its own handle and flushes each one,
-- so flushing after each event keeps events and calls in order on the pipe.
procedure send(sequence event)
    puts(events, event & '\n')
    flush(events)
end procedure

procedure stop(integer line)
    stopped = 1
    send(sprintf("@lines_stopped\t%d", line))
    disable_trace()
    trace_off()
end procedure

procedure start_line(integer line)
    if lines_sent >= line_limit then
        stop(line)
        return
    end if
    lines_sent += 1
    send(sprintf("@line_started\t%d", line))
end procedure

procedure on_line()
    if stopped or events = -1 then
        return
    end if
    integer g = get_current_line()
    integer file = get_file_no(g)
    if main_file = 0 then
        sequence name = get_file_name(file)
        if not is_main(name) then
            return
        end if
        main_file = file
        read_end_lines(name)
    end if
    if file != main_file then
        return
    end if
    integer line = get_file_line(g)
    if line <= length(end_lines) and end_lines[line] != 0 then
        if end_lines[line] = -1 then
            return
        end if
        line = end_lines[line]
    end if
    start_line(line)
end procedure

-- The first frame after the debugger's own frames is the code that made the change.
-- Its line is right even after a call has returned into the line.
function changing_frame()
    sequence stack = call_stack()
    for i = 1 to length(stack) do
        if length(stack[i]) < 3 then
            if i < length(stack) then
                return stack[i + 1]
            end if
            exit
        end if
    end for
    return 0
end function

procedure on_variable(atom sym, integer user_requested)
    if stopped or events = -1 or main_file = 0 then
        return
    end if
    -- A loop variable or a private variable can only be changed by code in its own
    -- file, so one from another file is skipped before the slow call_stack() below.
    -- The library changes several of them on every world call.
    if find(peek(sym + ST_SCOPE), {SC_LOOP_VAR, SC_PRIVATE}) and peek(sym + ST_FILE_NO) != main_file then
        return
    end if
    if is_novalue(sym) then
        return
    end if
    object frame = changing_frame()
    if atom(frame) or not is_main(frame[CS_FILE_NAME]) then
        return
    end if
    send(sprintf("@variable_changed\t%d\t%s\t%s", {frame[CS_LINE_NO], get_name(sym), escape(format(read_object(sym + ST_OBJ)))}))
end procedure

procedure ignore() end procedure
procedure ignore_one(object x) end procedure

initialize_debugger(machine_func(M_INIT_DEBUGGER, {}))
set_debug_rid(DEBUG_SCREEN, routine_id("on_line"))
set_debug_rid(DISPLAY_VAR, routine_id("on_variable"))
set_debug_rid(UPDATE_GLOBALS, routine_id("ignore"))
set_debug_rid(ERASE_PRIVATES, routine_id("ignore_one"))
set_debug_rid(ERASE_SYMBOL, routine_id("ignore_one"))
set_debug_rid(SHOW_DEBUG, routine_id("ignore_one"))
