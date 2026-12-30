include maze.e

procedure report(integer steps)
    printf(1, "walked %d\n", steps)
end procedure

puts(1, "start\n")
move()
report(1)
print(1, {1, "ab"})
puts(1, 'x')
puts(1, "tab\there\n")
