class_name RTSMath
extends Object
## Small geometry helpers used across the framework.


## Distance on the ground plane (ignores height).
static func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Distance between the edges of two entities (center distance minus both radii).
static func edge_distance(a: RTSEntity, b: RTSEntity) -> float:
	return flat_distance(a.global_position, b.global_position) - a.data.radius - b.data.radius


## Grid offsets for [param count] units in a loose square formation, centered on zero,
## facing [param forward]. [param spacing] is the distance between neighbours.
static func formation_offsets(count: int, spacing: float, forward: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if count <= 0:
		return result
	var columns := ceili(sqrt(float(count)))
	var rows := ceili(float(count) / columns)
	var fwd := Vector3(forward.x, 0, forward.z)
	fwd = fwd.normalized() if fwd.length() > 0.001 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()
	for i in count:
		var row := i / columns
		var column := i % columns
		var in_row := mini(columns, count - row * columns)
		var x := (column - (in_row - 1) * 0.5) * spacing
		var z := ((rows - 1) * 0.5 - row) * spacing
		result.append(right * x + fwd * z)
	return result


## Intersection of a camera ray with the ground plane y = [param height].
static func ray_to_ground(camera: Camera3D, screen_position: Vector2, height: float = 0.0) -> Variant:
	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	return Plane(Vector3.UP, height).intersects_ray(origin, direction)
