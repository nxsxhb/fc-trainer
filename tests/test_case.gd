extends RefCounted
## Minimal test base. Suites extend this and define methods named test_*.

var failures: PackedStringArray = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func check_near(actual: float, expected: float, eps: float, msg: String) -> void:
	if absf(actual - expected) > eps:
		failures.append("%s (expected %.4f ± %.4f, got %.4f)" % [msg, expected, eps, actual])
