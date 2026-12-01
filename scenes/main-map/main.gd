extends Node3D

signal game_ready


func _ready() -> void:
	# Lock FPS to 60 for consistent performance
	Engine.max_fps = 60

	# Emit game_ready signal after warm-up frames so loading screen knows we're ready
	if has_signal("game_ready"):
		# Allow GPU shader & light compilation while loading screen still covers viewport
		var player := get_node_or_null("Player")
		if player != null and player.has_method("warmup_for_gameplay"):
			await player.call("warmup_for_gameplay")
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		emit_signal("game_ready")


func _process(_delta: float) -> void:
	pass


func _on_audio_stream_player_finished() -> void:
	$AudioStreamPlayer.play()
