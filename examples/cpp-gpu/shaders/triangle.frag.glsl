#version 450

// GLSL twin of kFragmentShaderMSL in ../triangle.cpp. See triangle.vert.glsl
// for how it reaches the program.

layout(location = 0) in  vec4 v_color;
layout(location = 0) out vec4 o_color;   // colour target 0

void main()
{
    o_color = v_color;
}
