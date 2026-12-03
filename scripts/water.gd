extends MeshInstance3D
## Animated river surface with drifting ripples and a fresnel sheen.

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.02, 0.11, 0.20, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.09, 0.33, 0.42, 1.0);
uniform vec2 tiling = vec2(140.0, 10.0);
uniform float flow_speed = 0.28;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 uv = UV * tiling;
	vec2 drift = vec2(TIME * flow_speed, TIME * flow_speed * 0.35);
	float n = vnoise(uv + drift) * 0.55;
	n += vnoise(uv * 2.7 - drift * 1.5) * 0.30;
	n += vnoise(uv * 6.3 + drift * 0.8) * 0.15;
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.32, 0.78, n));
	float sparkle = smoothstep(0.70, 0.94, n);
	ALBEDO = col + sparkle * 0.16;
	ROUGHNESS = 0.06;
	METALLIC = 0.25;
	SPECULAR = 0.8;
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.5);
	EMISSION = vec3(0.20, 0.36, 0.50) * fres * 0.45;
}
"""

var size := Vector2(920.0, 60.0)
var tiling := Vector2(140.0, 10.0)

func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = _shader()
	mat.set_shader_parameter("tiling", tiling)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static var _cached_shader: Shader

static func _shader() -> Shader:
	if _cached_shader == null:
		_cached_shader = Shader.new()
		_cached_shader.code = WATER_SHADER
	return _cached_shader
