class_name CleanPixels
extends CompositorEffect
## One invalid pixel (a light divided by nothing, a normal without length) is enough for the
## glow to spread it into a black square. Before the glow looks at the picture, this fills any
## such pixel in from its neighbours. It reads every pixel but writes only the broken ones.

const CODE := "#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D picture;
layout(push_constant, std430) uniform Push { ivec2 size; vec2 pad; } push;

bool broken(vec4 c) {
	return any(isnan(c)) || any(isinf(c)) || any(greaterThan(abs(c.rgb), vec3(6000.0)));
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, push.size))) return;
	vec4 c = imageLoad(picture, at);
	if (!broken(c)) return;
	vec4 sum = vec4(0.0);
	float n = 0.0;
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		ivec2 q = clamp(at + ivec2(x, y), ivec2(0), push.size - 1);
		vec4 s = imageLoad(picture, q);
		if (!broken(s)) { sum += s; n += 1.0; }
	}
	imageStore(picture, at, n > 0.0 ? sum / n : vec4(0.0, 0.0, 0.0, 1.0));
}
"

var _rd: RenderingDevice
var _shader: RID
var _pipe: RID


## Gives `env` the pass; without a rendering device (headless, or the compatibility renderer)
## nothing happens.
static func watch(env: WorldEnvironment) -> void:
	if RenderingServer.get_rendering_device() == null:
		return
	var c := Compositor.new()
	c.compositor_effects = [CleanPixels.new()]
	env.compositor = c


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	_rd = RenderingServer.get_rendering_device()
	if _rd:
		RenderingServer.call_on_render_thread(_prepare)


func _prepare() -> void:
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute = CODE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	if _shader.is_valid():
		_pipe = _rd.compute_pipeline_create(_shader)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _shader.is_valid():
		_rd.free_rid(_shader)  # the pipeline goes with it


func _render_callback(_type: int, data: RenderData) -> void:
	if not _pipe.is_valid():
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var push := PackedInt32Array([size.x, size.y, 0, 0]).to_byte_array()
	for view in buffers.get_view_count():
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u.binding = 0
		u.add_id(buffers.get_color_layer(view))
		var bound := UniformSetCacheRD.get_cache(_shader, 0, [u])
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipe)
		_rd.compute_list_bind_uniform_set(list, bound, 0)
		_rd.compute_list_set_push_constant(list, push, push.size())
		_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		_rd.compute_list_end()
