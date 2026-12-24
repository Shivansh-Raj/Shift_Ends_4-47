class_name ErrorCounter
extends Logger
## Counts engine/script errors while installed (OS.add_logger). Lets a test assert "this step raised no script error"
## directly, not only through tools/test.sh's log scan.

var errors: Array[String] = []


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
		_error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
	errors.append("%s:%d %s %s" % [file, line, code, rationale])


func _log_message(_message: String, _error: bool) -> void:
	pass
