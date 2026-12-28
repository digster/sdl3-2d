# `examples/cpp-bgfx/` — SDL3 + bgfx

Two C++ demos in one folder, both using [bgfx](https://github.com/bkaradzic/bgfx)
— a mature, BSD-2-licensed rendering library — as the GPU layer behind an
SDL3 window. Same scene as the [`cpp-gpu/`](../cpp-gpu/) example, rendered
through a different GPU abstraction so you can diff the two and see the
trade-offs side by side.

> **One of two optional examples in this repo, and the only macOS-only one.**
> The three core demos in `examples/{c,cpp,cpp-gpu}/` build on just
> `brew install sdl3`. bgfx is not in Homebrew, so it has to be built from
> source (steps below). The top-level Makefile and CMake **detect it
> optionally** and skip the bgfx targets with a note when it is absent or too
> old, so the other examples keep their stand-alone build guarantee.

## Contents

```
hello_bgfx.cpp         The wiring demo — SDL3↔bgfx handoff, clear, debug-text
                       overlay. No shaders, no buffers.
triangle_bgfx.cpp      The full hello-triangle — vertex/index buffers + offline-
                       compiled shaders + per-frame submit.
shaders/
  varying.def.sc       bgfx's central registry (attribute names → semantics).
  vs_triangle.sc       Vertex shader source — bgfx .sc dialect.
  fs_triangle.sc       Fragment shader source.
  README.md            Notes on the .sc files (including a comment-gotcha).
  build/               (gitignored) Cross-compiled per-renderer bytecode.
    metal/             Metal bytecode produced by `make bgfx-shaders` on macOS.
```

## Two demos, intentionally graduated

| Demo | What it teaches | Toolchain it needs |
|---|---|---|
| **`demo_bgfx`** (`hello_bgfx.cpp`) | The SDL3↔bgfx wiring — native window handoff, single-threaded mode opt-in, init, per-frame `setViewClear` + `touch` + `dbgTextPrintf` + `frame`. The new things. | bgfx headers + libs only. |
| **`demo_bgfx_triangle`** (`triangle_bgfx.cpp`) | Same wiring, plus `bgfx::VertexLayout`, vertex/index buffers via `bgfx::makeRef`, offline-compiled shader binaries loaded via `bgfx::createShader` / `bgfx::createProgram`, full submit cycle. | bgfx + the `shaderc` CLI (built as part of bgfx.cmake). |

Read `hello_bgfx.cpp` first; the triangle file's first half (init through view
clear) is intentionally identical so the additions on top are obvious.

## Installing bgfx on macOS

bgfx's official CMake wrapper repo, [bgfx.cmake](https://github.com/bkaradzic/bgfx.cmake),
builds bgfx, its two support libraries (bimg and bx) and the `shaderc` shader
compiler. Run this from the root of this repo:

```sh
git clone --depth 1 --branch v1.178.9699-627 \
    https://github.com/bkaradzic/bgfx.cmake third_party/bgfx.cmake

cmake -S third_party/bgfx.cmake -B third_party/bgfx.cmake/build \
      -DCMAKE_BUILD_TYPE=Release \
      -DBGFX_BUILD_EXAMPLES=OFF \
      -DCMAKE_INSTALL_PREFIX="$PWD/third_party/bgfx-install/install"
cmake --build third_party/bgfx.cmake/build --parallel 8     # about ten minutes
cmake --install third_party/bgfx.cmake/build
```

The configure step downloads the bgfx, bimg and bx sources, so it needs a network
connection. Afterwards you can delete `third_party/bgfx.cmake/` (about 1 GB);
only the installed files are used. Everything under `third_party/` is git-ignored.

**Use that exact version.** bgfx changes its C++ API often, and these examples
follow the one named above. The Makefile and CMake skip installs older than it. A
newer one may or may not compile.

**Upgrading an older checkout?** If `third_party/bgfx-install/` holds a bgfx.cmake
clone from before December 2026, delete that whole folder first. Otherwise the new
headers get mixed with leftovers from the old ones.

### Debug builds

To step into bgfx itself in lldb, use `-DCMAKE_BUILD_TYPE=Debug` in the configure
step and install again. Nothing changes on this repo's side.

## `BGFX_PREFIX` — non-default install locations

Both the Makefile and CMake honour `BGFX_PREFIX`, the directory you passed as
`CMAKE_INSTALL_PREFIX`:

```sh
# Build with a different prefix (Makefile)
make BGFX_PREFIX=/path/to/bgfx run-bgfx

# Same for CMake — pass via -D, or set an environment variable of the same name
cmake -B build -DBGFX_PREFIX=/path/to/bgfx
```

## Running

```sh
make run-bgfx                 # window with cleared bg + "renderer: Metal" overlay
make run-bgfx-triangle        # red/green/blue gradient triangle (compiles the
                              # shaders first if needed)
make bgfx-shaders             # only compile shaders/*.sc into shaders/build/metal/
make debug-bgfx               # build with -g -O0, drop into lldb
make debug-bgfx-triangle      # ditto for the triangle
./build/demo_bgfx          --frames 120   # quit by itself after 120 frames
./build/demo_bgfx_triangle --frames 120
```

Both need a real display: they hand bgfx a Cocoa window, which SDL's invisible
`dummy` video driver doesn't have.

## Cross-platform shaders

bgfx shader binaries are **renderer-specific** — a Metal binary won't run on
Vulkan or D3D. On macOS we only compile for Metal because that's the only
backend bgfx will select. To re-target other backends, re-run `shaderc` with
a different `-p` flag (see `shaders/README.md`):

```sh
PFX=third_party/bgfx-install/install
out=examples/cpp-bgfx/shaders/build
mkdir -p $out/spirv $out/d3d11

# SPIR-V (Vulkan, also bgfx's intermediate format)
$PFX/bin/shaderc -f examples/cpp-bgfx/shaders/vs_triangle.sc \
    --varyingdef examples/cpp-bgfx/shaders/varying.def.sc \
    -i $PFX/include/bgfx \
    --platform linux -p spirv --type vertex \
    -o $out/spirv/vs_triangle.bin

# DXBC (D3D11) — needs a shaderc built on Windows
$PFX/bin/shaderc -f examples/cpp-bgfx/shaders/vs_triangle.sc \
    --varyingdef examples/cpp-bgfx/shaders/varying.def.sc \
    -i $PFX/include/bgfx \
    --platform windows -p s_5_0 --type vertex \
    -o $out/d3d11/vs_triangle.bin
```

To actually USE those on the right machine you'd extend `load_shader_blob()`
in `triangle_bgfx.cpp` to choose the right subdirectory based on
`bgfx::getRendererType()`, and `describe_window()` to return that platform's
window handle. Left as an exercise — the single-platform default keeps this
example focused on the wiring. The
[bgfx track](https://digster.github.io/sdl3-tuts/bgfx/) of the SDL3 Recipes site
shows the cross-platform version.

## Why bgfx alongside SDL_GPU?

SDL_GPU and bgfx solve the same problem in two different idioms. Both
abstract Metal/Vulkan/D3D12 behind a portable API; both let you write one
shader and dispatch it to any backend. They differ in design centre:

|  | SDL_GPU (this repo's [`cpp-gpu/`](../cpp-gpu/)) | bgfx (this folder) |
|---|---|---|
| **Lifecycle** | Explicit: command buffer → render pass → bind pipeline → draw → submit. You build a `SDL_GPUGraphicsPipeline` once. | View-based: `setViewClear`, `submit(view, program)`, `frame()`. bgfx schedules and batches under the hood. |
| **Shader pipeline** | You pick a shader format SDL_GPU accepts (MSL, SPIR-V, DXIL) — [`cpp-gpu-shadercross/`](../cpp-gpu-shadercross/) handles that portably via HLSL→SPIR-V→native. | bgfx ships its own `.sc` dialect + `shaderc` compiler. One source, per-backend bytecode. |
| **Threading** | Main-thread, deterministic. | Multi-threaded by default with an explicit single-threaded opt-in (`bgfx::renderFrame()` before `init`). |
| **Maturity** | New (SDL3-era). | ~12 years; powers a long list of shipped games. |
| **Dependencies** | Just SDL3. | bgfx + bimg + bx, and `shaderc` to compile shaders. |
| **Footprint** | ~35 KB per demo binary. | ~3 MB per demo binary (static-linked bgfx). |

Both are interesting. Real projects pick on taste, team familiarity, and
whether they already have bgfx shader tooling in their pipeline. The two
examples in this repo render the same triangle so you can read both files
back-to-back and see exactly what each idiom asks of you.
