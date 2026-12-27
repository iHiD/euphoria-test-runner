include interop.e

-- Moves the character one cell forward.
public function move()
    interop:exec("move")
    return 0
end function

-- Turns the character 90 degrees to its left.
public function turn_left()
    interop:exec("turn_left")
    return 0
end function

-- Turns the character 90 degrees to its right.
public function turn_right()
    interop:exec("turn_right")
    return 0
end function

-- Says whether the cell ahead of the character is free.
public function can_move()
    return equal(interop:exec("can_move"), "true")
end function

-- Says whether the cell to the character's left is free.
public function can_turn_left()
    return equal(interop:exec("can_turn_left"), "true")
end function

-- Says whether the cell to the character's right is free.
public function can_turn_right()
    return equal(interop:exec("can_turn_right"), "true")
end function
