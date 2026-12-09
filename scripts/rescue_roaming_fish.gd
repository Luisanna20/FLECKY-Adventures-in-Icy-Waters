extends BayFish
## Individual journeys across the bay instead of fixed bait clusters.
var travel_goal := Vector3.ZERO
var travel_time := 0.0

func _physics_process(delta: float) -> void:
	if _caught: return
	travel_time-=delta
	if travel_time<=0 or global_position.distance_to(travel_goal)<2.0:
		travel_goal=Vector3(_random.randf_range(-34,30),_random.randf_range(-3.6,-1.4),_random.randf_range(-32,34))
		travel_time=_random.randf_range(22,36)
	_wander_direction=(travel_goal-global_position).normalized()
	_wander_timer=1.0
	# Base swimming retains fleeing, collision avoidance and skeletal animation.
	school_center=global_position
	super._physics_process(delta)
