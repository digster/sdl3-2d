#version 450

// GLSL twin of kVertexShaderMSL in ../triangle.cpp. Vulkan cannot read Metal
// source, so this file is compiled ahead of time to SPIR-V and embedded in
// ../triangle_spirv.h. After editing it, run `make gpu-spirv` (needs glslang),
// and make the same change to the MSL string.

layout(location = 0) out vec4 v_color;   // interpolated by the rasterizer

const vec2 positions[3] = vec2[](
    vec2( 0.0,  0.5),       // top   (red)
    vec2(-0.5, -0.5),       // left  (green)
    vec2( 0.5, -0.5)        // right (blue)
);
const vec3 colors[3] = vec3[](
    vec3(1.0, 0.0, 0.0),
    vec3(0.0, 1.0, 0.0),
    vec3(0.0, 0.0, 1.0)
);

void main()
{
    // gl_VertexIndex is Vulkan's spelling of Metal's [[vertex_id]].
    gl_Position = vec4(positions[gl_VertexIndex], 0.0, 1.0);
    v_color     = vec4(colors[gl_VertexIndex], 1.0);
}
