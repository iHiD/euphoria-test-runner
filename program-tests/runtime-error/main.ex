include maze.e

function pick(sequence s, integer i)
    if i > 100 then
        return pick(s, i - 1)
    end if
    return s[i]
end function

move()
? pick({1, 2}, 9)
