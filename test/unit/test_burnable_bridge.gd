extends GutTest
# ============================================================
# Unit tests for the BurnableBridge script (scripts/entities/
# burnable_bridge.gd). These exercise the presence / collision
# state machine without running the 4s burn animation:
#   ready -> present, single authored collision active
#   hide_instant() -> invisible, all collision off
#   restore() -> visible again, collision back on
# Segments are built at _ready but must stay disabled until a burn.
# ============================================================

const BurnableBridgeScript = preload("res://scripts/entities/burnable_bridge.gd")
const LevelScene = preload("res://scenes/levels/level_base.tscn")

var bridge: StaticBody2D
var original_shape: CollisionShape2D


func before_each():
	bridge = StaticBody2D.new()
	bridge.name = "BurnableBridge"
	bridge.set_script(BurnableBridgeScript)

	var sprite := Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = GradientTexture2D.new()  # dummy, non-null
	bridge.add_child(sprite)

	var rect := RectangleShape2D.new()
	rect.size = Vector2(864, 13)
	original_shape = CollisionShape2D.new()
	original_shape.name = "CollisionShape2D"
	original_shape.shape = rect
	original_shape.position = Vector2(3, 214)
	bridge.add_child(original_shape)

	add_child_autofree(bridge)  # fires _ready()


func test_ready_builds_segments_but_keeps_them_disabled():
	var segs := _segment_count()
	assert_eq(segs, bridge.segment_count, "one runtime segment per configured count")
	for i in bridge.segment_count:
		var s: CollisionShape2D = bridge.get_node("BurnSegment%d" % i)
		assert_true(s.disabled, "segments inert until the burn starts")
	assert_false(original_shape.disabled, "authored collision still live at rest")


func test_is_present_true_after_ready():
	assert_true(bridge.is_present())
	assert_true(bridge.visible)


func test_hide_instant_disables_everything():
	bridge.hide_instant()
	assert_false(bridge.is_present())
	assert_false(bridge.visible)
	assert_true(original_shape.disabled, "authored collision off when hidden")
	for i in bridge.segment_count:
		var s: CollisionShape2D = bridge.get_node("BurnSegment%d" % i)
		assert_true(s.disabled)


func test_restore_reenables_presence_and_collision():
	bridge.hide_instant()
	bridge.restore()
	assert_true(bridge.is_present())
	assert_true(bridge.visible)
	assert_false(original_shape.disabled, "collision live again after restore")
	for i in bridge.segment_count:
		var s: CollisionShape2D = bridge.get_node("BurnSegment%d" % i)
		assert_true(s.disabled, "segments stay disabled outside a burn")


func test_restore_then_hide_cycle_is_repeatable():
	for i in 3:
		bridge.restore()
		assert_true(bridge.is_present())
		bridge.hide_instant()
		assert_false(bridge.is_present())


func _segment_count() -> int:
	var n := 0
	for c in bridge.get_children():
		if c.name.begins_with("BurnSegment"):
			n += 1
	return n


# ---------------- End-to-end burn on the real level scene ----------------

func test_full_burn_on_real_level_ends_with_bridge_gone():
	var level := LevelScene.instantiate()
	level.name = "SmokeLevel"
	add_child_autofree(level)

	var b: StaticBody2D = level.get_node_or_null("Platforms/BurnableBridge")
	if b == null:
		fail_test("level_base has the BurnableBridge node")
		return
	assert_true(b.is_present(), "bridge present when the level loads")
	assert_almost_eq(b.burn_duration, 10.0, 0.01, "default burn uses ~10s Atari ST pacing")
	assert_not_null(b.get_node_or_null("FlameTongue0"), "left animated pixel flame tongue exists")
	assert_not_null(b.get_node_or_null("FlameTongue1"), "right animated pixel flame tongue exists")

	# Speed up duration inside the unit test so the suite stays fast.
	b.burn_duration = 1.0
	b.start_burn()
	assert_true(b.get_node("FlameTongue0").visible, "left flame visible during burn")
	assert_true(b.get_node("FlameTongue1").visible, "right flame visible during burn")
	await wait_seconds(1.0 + 0.5)

	assert_false(b.is_present(), "bridge fully gone after the burn completes")
	assert_false(b.visible)
	assert_false(b.get_node("FlameTongue0").visible, "left flame extinguished after burn")
	assert_false(b.get_node("FlameTongue1").visible, "right flame extinguished after burn")
	var original: CollisionShape2D = b.get_node("CollisionShape2D")
	assert_true(original.disabled, "authored collision disabled at the end")

	b.restore()
	assert_true(b.is_present(), "restore brings the bridge back for bonus waves")
