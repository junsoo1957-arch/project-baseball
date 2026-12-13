extends RefCounted
## Screen projection of a pitch from the painted hand socket to the judged plate target.
## The input advances linearly on the judge's flight clock.

const DEPTH_RATIO := 1.18
## Left/right here are camera coordinates for the right-handed rig.
## A positive x adds late glove-side velocity. Y adds late drop.
const BREAK_SHAPE := {
	"fastball": Vector2(0.0, 0.0),
	"curveball": Vector2(0.18, 0.42),
	"slider": Vector2(0.38, 0.12),
	"changeup": Vector2(-0.22, 0.27)
}


static func incoming(release: Vector2, target: Vector2, depth: float, pitch_type: String) -> Vector2:
	var time := clampf(depth, 0.0, 1.0)
	var progress := time / lerpf(DEPTH_RATIO, 1.0, time)
	var span := target - release
	var late := _break_vector(span, pitch_type) * (progress * progress * (1.0 - progress))
	return release + span * progress - late


## Derivative of the screen curve with respect to normalized flight time at the plate.
static func plate_tangent(release: Vector2, plate: Vector2, pitch_type: String) -> Vector2:
	var span := plate - release
	return (span + _break_vector(span, pitch_type)) * DEPTH_RATIO


static func _break_vector(span: Vector2, pitch_type: String) -> Vector2:
	var bend: Vector2 = BREAK_SHAPE.get(pitch_type, Vector2.ZERO)
	return Vector2(absf(span.x), span.y) * bend


## Continues along the incoming tangent, then slows into the receiving glove.
static func receive(plate: Vector2, incoming_velocity: Vector2, mitt: Vector2, duration: float, elapsed: float) -> Vector2:
	if not mitt.is_finite():
		return plate + incoming_velocity * elapsed
	var time := clampf(elapsed / duration, 0.0, 1.0)
	var lead := plate + incoming_velocity * (duration / 3.0)
	return plate.bezier_interpolate(lead, mitt, mitt, time)


## Interpolate inverse radius, since apparent size is inversely proportional to distance.
static func radius(start: float, plate: float, depth: float) -> float:
	return 1.0 / lerpf(1.0 / start, 1.0 / plate, clampf(depth, 0.0, 1.0))
