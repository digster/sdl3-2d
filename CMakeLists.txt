# CMakeLists.txt — ALTERNATIVE build path (the Makefile is the primary one).
#
# Use this if you want IDE integration (CLion/VS Code/Xcode) or plan to grow
# this into a larger, multi-platform project. It finds SDL3 via the CMake
# package config Homebrew installs at /opt/homebrew/lib/cmake/SDL3.
#
#   cmake -B build
#   cmake --build build
#   ./build/bin/demo_traditional   ./build/bin/demo_callbacks
#   ./build/bin/demo_gpu
#   ./build/bin/demo_gpu_shadercross    (only if SDL_shadercross is installed)
#   ./build/bin/demo_bgfx               (only on macOS, if bgfx is found at
#   ./build/bin/demo_bgfx_triangle       BGFX_PREFIX)
#
# The last three load compiled shaders at startup; `make shaders` and
# `make bgfx-shaders` produce those (this file does not).
#
# The demos are FULLY INDEPENDENT: each executable is built only from its own
# folder (examples/c, examples/cpp, examples/cpp-gpu, examples/cpp-gpu-shadercross,
# examples/cpp-bgfx), with that folder on its private include path. There is
# no shared gfx library and no cross-linking. The shadercross and bgfx targets
# are independently optional — see the find_package blocks at the bottom.

cmake_minimum_required(VERSION 3.16)

# C for the C example, CXX for the C++ example — two separate languages, two
# separate targets, nothing linked across the boundary.
project(sdl3_2d LANGUAGES C CXX)

# Emit build/<dir>/compile_commands.json so editor language servers (clangd,
# VS Code C/C++) parse files with the SAME SDL3 include paths and flags the
# real build uses. Without this the editor parses each file with no flags,
# can't find <SDL3/SDL.h>, and floods the file with phantom "unknown type"
# errors even though the build itself is fine.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Put the programs in <build>/bin. The Makefile writes its own demos straight
# into build/, so with `cmake -B build` the two would otherwise overwrite each
# other's binaries, and `make` would mistake a CMake build for its own.
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin")

# Default to a debuggable build if the user didn't pick a config.
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Debug)
endif()

# CONFIG mode = use SDL3's own installed SDL3Config.cmake.
find_package(SDL3 REQUIRED CONFIG)

# --- C example — traditional hand-written loop. Compiles its own gfx.c. ---
add_executable(demo_traditional
    examples/c/traditional.c
    examples/c/gfx.c)
target_include_directories(demo_traditional PRIVATE examples/c)
target_link_libraries(demo_traditional PRIVATE SDL3::SDL3)
target_compile_options(demo_traditional PRIVATE -Wall -Wextra)

# --- C++ example — SDL3 callback model. Compiles its own gfx.cpp. The program's
#     real main() comes from including <SDL3/SDL_main.h>; unlike SDL2 there is no
#     separate SDL_main library to link. ---
add_executable(demo_callbacks
    examples/cpp/callbacks.cpp
    examples/cpp/gfx.cpp)
target_include_directories(demo_callbacks PRIVATE examples/cpp)
target_link_libraries(demo_callbacks PRIVATE SDL3::SDL3)
target_compile_options(demo_callbacks PRIVATE -Wall -Wextra)

# --- C++ SDL_GPU example — a basic graphics pipeline (the "hello triangle")
#     on SDL3's GPU API, which abstracts Metal/Vulkan/D3D12. Single self-
#     contained translation unit: the shaders are embedded (MSL for Metal,
#     SPIR-V for Vulkan), so there is no gfx and nothing shared with the other
#     examples. Its own private include path keeps the cpp-gpu folder isolated
#     from cpp. ---
add_executable(demo_gpu
    examples/cpp-gpu/triangle.cpp)
target_include_directories(demo_gpu PRIVATE examples/cpp-gpu)
target_link_libraries(demo_gpu PRIVATE SDL3::SDL3)
target_compile_options(demo_gpu PRIVATE -Wall -Wextra)

# --- C++ SDL_GPU + SDL_shadercross example — cross-platform shaders authored
#     ONCE in HLSL and runtime-translated to whatever the GPU backend wants
#     (SPIR-V on Vulkan, MSL on Metal, DXIL on D3D12). It depends on more than
#     SDL3 itself, so it is OPTIONAL: detected via find_package and skipped with
#     a note if missing, keeping the three core demos building cleanly on a
#     machine that only has SDL3. See examples/cpp-gpu-shadercross/README.md
#     for shadercross build instructions on macOS. ---
find_package(SDL3_shadercross CONFIG QUIET)
if(SDL3_shadercross_FOUND)
    add_executable(demo_gpu_shadercross
        examples/cpp-gpu-shadercross/triangle_shadercross.cpp)
    target_include_directories(demo_gpu_shadercross
        PRIVATE examples/cpp-gpu-shadercross)
    # Upstream may export either the shared or the namespaced umbrella target
    # depending on how shadercross was configured (-DSDLSHADERCROSS_SHARED /
    # -DSDLSHADERCROSS_STATIC). Prefer the shared variant, fall back to either.
    if(TARGET SDL3_shadercross::SDL3_shadercross-shared)
        target_link_libraries(demo_gpu_shadercross
            PRIVATE SDL3::SDL3 SDL3_shadercross::SDL3_shadercross-shared)
    elseif(TARGET SDL3_shadercross::SDL3_shadercross-static)
        target_link_libraries(demo_gpu_shadercross
            PRIVATE SDL3::SDL3 SDL3_shadercross::SDL3_shadercross-static)
    else()
        target_link_libraries(demo_gpu_shadercross
            PRIVATE SDL3::SDL3 SDL3_shadercross::SDL3_shadercross)
    endif()
    target_compile_options(demo_gpu_shadercross PRIVATE -Wall -Wextra)
    # Where `make shaders` puts its output. Absolute, so the demo can be started
    # from any directory.
    target_compile_definitions(demo_gpu_shadercross PRIVATE
        SHADER_DIR="${CMAKE_SOURCE_DIR}/examples/cpp-gpu-shadercross/shaders/build")
else()
    message(STATUS
        "SDL_shadercross not found — skipping demo_gpu_shadercross. "
        "See examples/cpp-gpu-shadercross/README.md to build it from source.")
endif()

# --- C++ bgfx examples — alternate GPU abstraction (Metal/Vulkan/D3D12 abstracted
#     under one rendering library). Optional, like shadercross, and macOS-only.
#     Two binaries from one folder: hello_bgfx (clear + debug text) and
#     triangle_bgfx (full hello-triangle with vertex/index buffers +
#     offline-compiled shaders).
#
#     Found through the package config that `cmake --install` on bgfx.cmake
#     writes under BGFX_PREFIX. Override it with -DBGFX_PREFIX=/path, or with an
#     environment variable of the same name. See examples/cpp-bgfx/README.md for
#     the setup. ---
if(DEFINED ENV{BGFX_PREFIX})
    set(_bgfx_default "$ENV{BGFX_PREFIX}")
else()
    set(_bgfx_default "${CMAKE_SOURCE_DIR}/third_party/bgfx-install/install")
endif()
set(BGFX_PREFIX "${_bgfx_default}" CACHE PATH "Where bgfx.cmake was installed")

# bgfx changes its C++ API often. The examples use the SwapChain-based init, so
# an install older than this would fail to compile; skip it with a note instead.
set(_bgfx_min_api 178)

set(_bgfx_skip "")
if(NOT APPLE)
    set(_bgfx_skip "The bgfx demos are macOS-only")
else()
    find_package(bgfx CONFIG QUIET HINTS "${BGFX_PREFIX}")
    if(NOT bgfx_FOUND)
        set(_bgfx_skip "bgfx not found at BGFX_PREFIX=${BGFX_PREFIX}")
    else()
        set(_bgfx_api 0)
        get_target_property(_bgfx_includes bgfx::bgfx INTERFACE_INCLUDE_DIRECTORIES)
        foreach(dir IN LISTS _bgfx_includes)
            if(EXISTS "${dir}/bgfx/defines.h")
                file(STRINGS "${dir}/bgfx/defines.h" _bgfx_line REGEX "define BGFX_API_VERSION")
                if(_bgfx_line MATCHES "UINT32_C\\(([0-9]+)\\)")
                    set(_bgfx_api "${CMAKE_MATCH_1}")
                endif()
            endif()
        endforeach()
        if(_bgfx_api LESS _bgfx_min_api)
            set(_bgfx_skip "bgfx at ${BGFX_PREFIX} is too old (API ${_bgfx_api}, need ${_bgfx_min_api} or newer)")
        endif()
    endif()
endif()

if(_bgfx_skip)
    message(STATUS
        "${_bgfx_skip} — skipping demo_bgfx / demo_bgfx_triangle. "
        "See examples/cpp-bgfx/README.md.")
else()
    add_executable(demo_bgfx          examples/cpp-bgfx/hello_bgfx.cpp)
    add_executable(demo_bgfx_triangle examples/cpp-bgfx/triangle_bgfx.cpp)
    foreach(tgt demo_bgfx demo_bgfx_triangle)
        # Per-target isolation: each folder is its own private include root, same
        # rule as the other examples above.
        target_include_directories(${tgt} PRIVATE examples/cpp-bgfx)
        # bgfx's package also brings the Apple frameworks its Metal backend needs.
        target_link_libraries(${tgt} PRIVATE SDL3::SDL3 bgfx::bgfx bgfx::bimg bgfx::bx)
        target_compile_features(${tgt} PRIVATE cxx_std_20)   # what bgfx itself is built with
        target_compile_options(${tgt} PRIVATE -Wall -Wextra)
        target_compile_definitions(${tgt} PRIVATE
            SHADER_DIR="${CMAKE_SOURCE_DIR}/examples/cpp-bgfx/shaders/build")
    endforeach()
endif()
