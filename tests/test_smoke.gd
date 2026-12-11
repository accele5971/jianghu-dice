extends "res://tests/test_case.gd"

func test_runner_works() -> void:
	assert_eq(1 + 1, 2, "arithmetic")
