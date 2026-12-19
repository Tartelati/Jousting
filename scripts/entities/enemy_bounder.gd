extends "res://scripts/entities/enemy_base.gd"

func _ready():
	enemy_kind = "basic"
	super._ready()
	points_value = 500
	move_speed = 95.0
	
	
# Override the flying process for this specific enemy type
func process_flying(delta):
	screen_wrapping()
	
	# Bounder just bounces around randomly
	# Apply gravity
	velocity.y += gravity * delta
	
	# Random flapping
	if randf() < 0.03:  # 3% chance per frame to flap
		velocity.y = flap_force
		SoundManager.play_sfx(_flap_sfx_key())
	
	# Horizontal movement
	velocity.x = direction * move_speed

	_avoid_lava()
	move_and_slide()
