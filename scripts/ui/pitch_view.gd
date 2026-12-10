extends RefCounted
## A screen-space curve from the actual throwing socket to the judged plate
## target. Both coordinates progress monotonically; the clock is the judge's.

const BREAK_SHAPE := {
	"fastball": Vector2(0.0, 0.0),
	"curveball": Vector2(-0.32, -0.78),
	"slider": Vector2(-0.76, -0.20),
	"changeup": Vector2(-0.14, -0.51)
}


static func incoming(release: Vector2, target: Vector2, depth: float, pitch_type: String) -> Vector2:
	var progress := clampf(depth, 0.0, 1.0)
	var bend: Vector2 = BREAK_SHAPE.get(pitch_type, Vector2.ZERO)
	return release + (target - release) * (Vector2.ONE * progress + bend * (progress * (1.0 - progress)))
