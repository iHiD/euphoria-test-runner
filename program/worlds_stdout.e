-- Sends each print to standard output as @stdout_written, with the line of main.ex
-- that printed it, in place of the print itself. It replaces puts, printf and print
-- for the whole program. "? x" is a statement that can't be replaced, so its output
-- still goes to standard output, with no line.
without trace
without warning {override}

include euphoria/debug/debug.e
include std/io.e
include std/text.e

integer prints = -1
object prints_path = getenv("INTEROP_CALLS")
if sequence(prints_path) then
    prints = open(prints_path, "w")
end if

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

-- The nearest frame in main.ex is the line that printed.
function printing_line()
    sequence stack = call_stack()
    for i = 1 to length(stack) do
        if length(stack[i]) >= 3 then
            sequence file = stack[i][CS_FILE_NAME]
            integer start = length(file) - 6
            if start >= 1 and equal(file[start..$], "main.ex") then
                if start = 1 or file[start - 1] = '/' then
                    return sprintf("%d", stack[i][CS_LINE_NO])
                end if
            end if
        end if
    end for
    return ""
end function

procedure send(object text)
    if atom(text) then
        text = {text}
    end if
    eu:puts(prints, "@stdout_written\t" & printing_line() & "\t" & escape(text) & "\n")
    flush(prints)
end procedure

override procedure puts(integer fn, object text)
    if fn = 1 and prints != -1 then
        send(text)
    else
        eu:puts(fn, text)
    end if
end procedure

override procedure printf(integer fn, sequence format, object values = {})
    if fn = 1 and prints != -1 then
        send(sprintf(format, values))
    else
        eu:printf(fn, format, values)
    end if
end procedure

override procedure print(integer fn, object x)
    if fn = 1 and prints != -1 then
        send(sprint(x))
    else
        eu:print(fn, x)
    end if
end procedure
