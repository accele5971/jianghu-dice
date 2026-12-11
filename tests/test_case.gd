## Base class for headless tests. Methods named test_* are run by run_tests.gd.
extends RefCounted

var failures: Array[String] = []

func assert_true(cond: bool, msg := "") -> void:
	if not cond:
		failures.append("expected true: " + msg)

func assert_eq(actual, expected, msg := "") -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, str(expected), str(actual)])

func assert_almost(actual: float, expected: float, eps := 0.001, msg := "") -> void:
	if absf(actual - expected) > eps:
		failures.append("%s: expected %f±%f, got %f" % [msg, expected, eps, actual])
