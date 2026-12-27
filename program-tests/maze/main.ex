include maze.e

move()
if can_move() then
    turn_left()
else
    turn_right()
end if

puts(1, "finished\n")
abort(3)
