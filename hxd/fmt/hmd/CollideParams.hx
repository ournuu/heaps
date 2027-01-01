package hxd.fmt.hmd;

/** Shared collision configuration; does not depend on the FBX exporter. */
typedef CollideParams = {
	?useDefault : Bool,
	?unit : Float,
	?scale : Float,
	?maxConvexHulls : Int,
	?mesh : String,
	?shapes : Array<ShapeColliderParams>
}

typedef ShapeColliderParams = {
	type : ShapeColliderType,
	position : { x : Float, y : Float, z : Float },
	?halfExtent : { x : Float, y : Float, z : Float },
	?rotation : { x : Float, y : Float, z : Float },
	?radius : Float,
}

enum abstract ShapeColliderType(String) to String {
	var Sphere;
	var Box;
	var Capsule;
	var Cylinder;
}
