#!/bin/sh
# hlsl_sync_test.sh — triangle_shadercross.cpp embeds the same HLSL that is in
# shaders/*.hlsl. Fail if someone edits only one of them.
#
# Comments and whitespace are ignored, because only the files are annotated.
set -u
dir=$(dirname "$0")/../examples/cpp-gpu-shadercross

normalize() { sed 's,//.*,,' | tr -d ' \t\n\r'; }

# Print the body of the C++ raw string assigned to variable $1.
embedded() { awk -v name="$1" 'index($0, name " = R\"hlsl(") { on = 1; next } /^\)hlsl"/ { on = 0 } on' \
                 "$dir/triangle_shadercross.cpp"; }

status=0
compare() {
    a=$(embedded "$1" | normalize)
    b=$(normalize < "$dir/shaders/$2")
    if [ -z "$a" ] || [ "$a" != "$b" ]; then
        echo "FAIL: $1 in triangle_shadercross.cpp differs from shaders/$2"
        status=1
    fi
}
compare kVertexShaderHLSL   triangle.vert.hlsl
compare kFragmentShaderHLSL triangle.frag.hlsl

[ "$status" -eq 0 ] && echo "hlsl_sync_test: ok"
exit "$status"
