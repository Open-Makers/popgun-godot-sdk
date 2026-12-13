extends Node
## Example 4: Allocate a regional server via `POST /matchmake` and connect `PopgunClient`.
##
## Sends player region pings to the PopGun Matchmaker HTTP API, handles `200` and `503`,
## and connects the GDExtension client directly to the allocated UDP endpoint.

@export var matchmaker_url := "http://127.0.0.1:8080"
@export var ruleset := "fps" # "space", "fps", "moba", or "test"
@export var max_players := 16

var _client: PopgunClient
var _http: HTTPRequest


func _ready() -> void:
	_client = PopgunClient.new()
	_client.auto_connect = false
	add_child(_client)

	_http = HTTPRequest.new()
	_http.timeout = 5.0
	_http.request_completed.connect(_on_matchmake_completed)
	add_child(_http)

	request_match()


func request_match() -> void:
	var payload := JSON.stringify({
		"rules": ruleset,
		"max_players": max_players,
		"pings": [
			{"region": "eu-central", "rtt_ms": 22},
			{"region": "us-east", "rtt_ms": 95},
		],
	})
	var err := _http.request(
		matchmaker_url.trim_suffix("/") + "/matchmake",
		PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST,
		payload
	)
	if err != OK:
		push_error("Matchmake HTTPRequest failed to start: %d" % err)


func _on_matchmake_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		push_error("Matchmaker unreachable (HTTPRequest result %d)" % result)
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if response_code == 200 and parsed is Dictionary:
		var endpoint := str(parsed.get("endpoint", "")).strip_edges()
		var region := str(parsed.get("region", "?"))
		print("Allocated %s in %s (warm=%s)" % [endpoint, region, str(parsed.get("from_warm_pool", false))])
		_client.connect_to(endpoint)
	elif response_code == 503:
		push_warning("Matchmaker has no available server capacity (503 no_capacity)")
	else:
		push_error("Matchmaker returned HTTP %d: %s" % [response_code, body.get_string_from_utf8()])
