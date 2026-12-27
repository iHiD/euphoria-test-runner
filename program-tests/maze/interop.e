namespace interop

include euphoria/debug/debug.e
include std/convert.e
include std/io.e

object calls_path = getenv("INTEROP_CALLS")
object replies_path = getenv("INTEROP_REPLIES")
if atom(calls_path) or atom(replies_path) then
    puts(2, "INTEROP_CALLS and INTEROP_REPLIES must be set.\n")
    abort(1)
end if

integer calls = open(calls_path, "w")
integer replies = open(replies_path, "r")

-- A frame of the call stack holds the line that runs after its call returns.
-- Every function of a world returns a value, so the statement that called it
-- still has work to do, and that line is the line of the call.
function caller_line()
    sequence stack = call_stack()
    for i = 1 to length(stack) do
        sequence file = stack[i][CS_FILE_NAME]
        integer start = length(file) - 6
        if start >= 1 and equal(file[start..$], "main.ex") and (start = 1 or file[start - 1] = '/') then
            return stack[i][CS_LINE_NO]
        end if
    end for
    return 0
end function

-- Sends one call with the line of main.ex that made it, and returns the reply's value.
-- It stops the program if the engine replies with an error, or says the scenario is complete.
public function exec(sequence name, sequence arguments = {})
    sequence message = name & sprintf("\t%d", caller_line())
    for i = 1 to length(arguments) do
        message &= '\t' & arguments[i]
    end for
    puts(calls, message & '\n')
    flush(calls)

    object reply = gets(replies)
    if atom(reply) then
        reply = ""
    elsif length(reply) and reply[$] = '\n' then
        reply = reply[1..$ - 1]
    end if

    sequence status = reply
    sequence result = ""
    integer tab = find('\t', reply)
    if tab then
        status = reply[1..tab - 1]
        result = reply[tab + 1..$]
    end if
    if equal(status, "done") then
        abort(0)
    end if
    if not equal(status, "ok") then
        abort(1)
    end if
    return result
end function

public function from_number(atom number)
    if integer(number) then
        return sprintf("%d", number)
    end if
    return sprintf("%.15g", number)
end function

public function from_boolean(atom boolean)
    if boolean then
        return "true"
    end if
    return "false"
end function

public function as_number(sequence reply)
    return to_number(reply)
end function

exec("program_started")
