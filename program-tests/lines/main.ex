include maze.e

function walk(integer steps)
    for step = 1 to steps do
        move()
    end for
    return steps
end function

integer total = walk(2)
move() move()
sequence names = {"a", "b"}
names = append(names, "c")
while total < 4 do
    total += 1
end while
