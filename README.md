# sdl3-2d

A small, reusable **SDL3** starter for macOS and Linux. It ships **five fully
independent examples**, each in its own folder and each isolating one thing to
learn. The three core examples need nothing but SDL3; the last two are optional.

- **`examples/c/`** — pure **C**, hand-written `while` game loop, 2D renderer.
- **`examples/cpp/`** — pure **C++**, SDL3 callback loop, 2D renderer.
- **`examples/cpp-gpu/`** — **C++**, the lower-level **`SDL_GPU`** API: a basic
  graphics pipeline (the "hello triangle"), running on Metal or Vulkan.
- **`examples/cpp-gpu-shadercross/`** — **C++**, the same pipeline but with
  **cross-platform shaders** authored once in HLSL and translated to
  MSL/SPIRV/DXIL at runtime via **`SDL_shadercross`** (optional; see
  [its README](examples/cpp-gpu-shadercross/README.md); detected optionally
  so the other examples keep building without it).
- **`examples/cpp-bgfx/`** — **C++**, the same hello-triangle (plus a
  no-shader sibling demo) re-implemented on top of [**bgfx**](https://github.com/bkaradzic/bgfx)
  — a long-running cross-platform rendering library — instead of SDL_GPU.
  Read alongside `cpp-gpu/` to see two GPU abstractions on the same SDL3
  windowing layer (optional and macOS-only; see
  [its README](examples/cpp-bgfx/README.md) for the bgfx.cmake install).

The examples share **no source**. Copy any folder out on its own and it still
builds — that independence (not code reuse) is the point of the template.

Want step-by-step lessons? The
[**SDL3 Recipes**](https://digster.github.io/sdl3-tuts/) site builds on this
template; see [Recipes](#recipes) below.

## What you get

| Path | Purpose |
|---|---|
| `examples/c/gfx.h` + `gfx.c` | The C example's own drawing API + implementation (also the API reference — every function is documented inline). Plain C, `gfx_` prefix. |
| `examples/c/traditional.c` | C example using a hand-written `while` game loop. |
| `examples/cpp/gfx.hpp` + `gfx.cpp` | The C++ example's own, idiomatic copy: a `gfx::` namespace, no `extern "C"`. |
| `examples/cpp/callbacks.cpp` | C++ example using SDL3's `SDL_AppInit/Iterate/Event/Quit` callback model. |
| `examples/cpp-gpu/triangle.cpp` | C++ example: a basic **`SDL_GPU`** graphics pipeline (device → shaders → pipeline → render pass). Callback model, no `gfx` — see below. |
| `examples/cpp-gpu/triangle_spirv.h` | The same two shaders precompiled for Vulkan. Generated from `shaders/*.glsl` by `make gpu-spirv` and committed, so a normal build needs no shader compiler. |
| `examples/cpp-gpu-shadercross/triangle_shadercross.cpp` | C++ example: the **same triangle, cross-platform shaders**. One SPIR-V input → backend-native (MSL/SPIRV/DXIL) via `SDL_shadercross`. Two run modes: pre-compiled `.spv` from `make shaders` (default), or embedded HLSL compiled at runtime. |
| `examples/cpp-gpu-shadercross/shaders/*.glsl` | The shader sources the **default** workflow uses: `make shaders` compiles them to `.spv`. |
| `examples/cpp-gpu-shadercross/shaders/*.hlsl` | The same shaders in HLSL, for `make shaders-hlsl`. Also embedded as strings in the `.cpp` for `--mode runtime`. |
| `examples/cpp-bgfx/hello_bgfx.cpp` | C++ example: SDL3 + **bgfx** wiring — clear + bgfx debug-text overlay. No shader pipeline; teaches the platform-data handoff, single-threaded mode opt-in, and the per-frame `setViewClear`/`touch`/`frame` lifecycle. |
| `examples/cpp-bgfx/triangle_bgfx.cpp` | C++ example: the **same hello-triangle as `cpp-gpu/`**, rendered through bgfx. Vertex/index buffers via `bgfx::makeRef`, offline-compiled `.sc` shader bytecode loaded at runtime, full `submit(view, program)` cycle. |
| `examples/cpp-bgfx/shaders/*.sc` | bgfx-flavoured shader sources (extended GLSL). Compiled to Metal bytecode by `make bgfx-shaders` via bgfx's bundled `shaderc`. |
| `tests/` | Automated checks behind `make test` — see [Testing](#testing). |
| `Makefile` | Primary build/run/debug driver (pkg-config based). Independent targets, optional shadercross + bgfx detection. |
| `CMakeLists.txt` | Alternative build path (IDE-friendly, `find_package(SDL3)` + optional `find_package(SDL3_shadercross)` + optional `find_package(bgfx)`). |

The two **2D-renderer** examples (`c/`, `cpp/`) render the same scene (every
helper exercised once, plus a delta-time–driven bouncing ball) so you can
compare the two loop styles side by side — implemented separately in each
language. The **GPU** example (`cpp-gpu/`) is deliberately different: it drops
to SDL3's `SDL_GPU` API and draws a single gradient triangle to show the
graphics-pipeline machinery itself (see *The GPU pipeline example* below). The
**shadercross** example (`cpp-gpu-shadercross/`) draws the *same* triangle but
replaces the hand-made copy per graphics API with SDL_shadercross, which
translates one shader for Metal/Vulkan/D3D12 (see *The cross-platform shaders
example* below).

## Prerequisites (one-time, manual)

SDL3 is not bundled. On macOS, install it with Homebrew:

```sh
brew install sdl3
```

`clang` and `make` ship with the Xcode Command Line Tools (`xcode-select
--install`). CMake is only needed for the alternative build path
(`brew install cmake`).

On Linux, install your distribution's SDL3 development package plus `clang`,
`make` and `pkg-config`. The GPU example also needs a Vulkan driver. To use gcc
instead of clang, add `CC=gcc CXX=g++` to the `make` command.

## Build & run (Makefile — primary)

```sh
make                       # build all available demos into build/   (release, -O2)
make run-c                 # build + run the C / traditional-loop demo
make run-cpp               # build + run the C++ / callbacks demo
make run-gpu               # build + run the C++ / SDL_GPU triangle demo
make run-shadercross       # build + run the C++ / SDL_shadercross demo (needs shadercross)
make run-bgfx              # build + run the C++ / bgfx hello demo (needs bgfx)
make run-bgfx-triangle     # build + run the C++ / bgfx hello-triangle demo (needs bgfx)
make test                  # run the automated checks (no window or GPU needed)
make smoke                 # build all, run each for 120 frames, exit (needs a display + GPU)
make shaders               # compile the shadercross demo's GLSL to SPIR-V via glslangValidator
                           # (no DXC needed). Writes into examples/cpp-gpu-shadercross/shaders/build/
make shaders-hlsl          # same idea but from HLSL via the `shadercross` CLI (needs DXC)
make bgfx-shaders          # compile the .sc bgfx shader sources to Metal bytecode via
                           # bgfx's `shaderc`. Writes into examples/cpp-bgfx/shaders/build/metal/
make gpu-spirv             # regenerate examples/cpp-gpu/triangle_spirv.h after editing its
                           # GLSL shaders (needs glslangValidator)
make debug-c               # build C demo with -g -O0 and open lldb
make debug-cpp             # build C++ demo with -g -O0 and open lldb
make debug-gpu             # build GPU demo with -g -O0 and open lldb
make debug-shadercross     # build shadercross demo with -g -O0 and open lldb
make debug-bgfx            # build bgfx hello demo with -g -O0 and open lldb
make debug-bgfx-triangle   # build bgfx triangle demo with -g -O0 and open lldb
make compdb                # (re)generate compile_commands.json for editor IntelliSense
make clean                 # remove everything the Makefile built
```

> `make run-shadercross` and `make debug-shadercross` require SDL_shadercross —
> see [its README](examples/cpp-gpu-shadercross/README.md).
> `make run-bgfx*`, `make debug-bgfx*`, and `make bgfx-shaders` require bgfx —
> see [its README](examples/cpp-bgfx/README.md). The default `make`, `make test`
> and `make smoke` skip those optional demos with a note when something they need
> is absent.

The `run-*` targets compile any shaders their demo needs, so you never have to
run `make shaders` or `make bgfx-shaders` first.

Force a debug build for any target with `make DEBUG=1 <target>`. Release
programs go to `build/` and debug ones to `build/debug/`, so switching between
them always gives you the one you asked for.

### Controls

- `Esc` or the window close button — quit.
- Key presses, mouse clicks, and window resizes are logged to the console.
- `--frames N` on any demo quits after N frames, for unattended runs.

## Build & run (CMake — alternative)

Use this for IDE integration or if the project grows:

```sh
cmake -B build
cmake --build build
./build/bin/demo_traditional
./build/bin/demo_callbacks
./build/bin/demo_gpu
./build/bin/demo_gpu_shadercross  # only if SDL_shadercross was found; run `make shaders` first
./build/bin/demo_bgfx             # only on macOS, if bgfx was found at BGFX_PREFIX
./build/bin/demo_bgfx_triangle    #   same; run `make bgfx-shaders` first
```

CMake puts its programs in `build/bin/`, away from the Makefile's, so you can
use both in the same checkout.

## Editor / IDE setup (IntelliSense)

The build works without this — it only fixes the editor. SDL3's flags reach
the compiler at build time (`pkg-config`), but a language server parses each
file with no flags, can't find `<SDL3/SDL.h>`, and floods the file with
phantom *"unknown type `SDL_Renderer`"* errors. The fix is a compilation
database that hands the editor the real per-file flags:

```sh
make compdb     # writes build/cmake/compile_commands.json, symlinks it to root
```

Then reload VS Code (or run *"clangd: Restart language server"*).

- **clangd (recommended, default config):** `.vscode/` ships pre-wired —
  install the [clangd extension](https://marketplace.visualstudio.com/items?itemName=llvm-vs-code-extensions.vscode-clangd)
  and it auto-discovers the database. The Microsoft C/C++ IntelliSense engine
  is disabled in `.vscode/settings.json` so the two language servers don't
  emit duplicate squiggles.
- **Prefer the Microsoft C/C++ extension?** Set
  `"C_Cpp.intelliSenseEngine": "default"` in `.vscode/settings.json` and
  disable the clangd extension — `.vscode/c_cpp_properties.json` already
  points it at the same `compile_commands.json`.
- **No CMake?** The committed `.clangd` adds the Homebrew SDL3 include path, so
  clangd mostly works without `make compdb` too. Edit that path for
  Intel (`/usr/local`) or a custom prefix.

## The drawing API

All coordinates are `float`. Every shape draws with the renderer's *current*
draw colour, so the pattern is always: pick a colour, then draw. The two
examples expose the same operations under each language's native scoping —
the **C** copy uses a `gfx_` prefix, the **C++** copy a `gfx::` namespace:

```c
// C  (examples/c/gfx.h)            // C++ (examples/cpp/gfx.hpp)
gfx_clear        (ren, r,g,b);      gfx::clear        (ren, r,g,b);
gfx_set_color    (ren, r,g,b,a);    gfx::set_color    (ren, r,g,b,a);  // 0..255
gfx_point        (ren, x,y);        gfx::point        (ren, x,y);
gfx_line         (ren, x1,y1,x2,y2);gfx::line         (ren, x1,y1,x2,y2);
gfx_rect         (ren, x,y,w,h);    gfx::rect         (ren, x,y,w,h);   // outline
gfx_fill_rect    (ren, x,y,w,h);    gfx::fill_rect    (ren, x,y,w,h);   // filled
gfx_circle       (ren, cx,cy,r);    gfx::circle       (ren, cx,cy,r);   // outline
gfx_fill_circle  (ren, cx,cy,r);    gfx::fill_circle  (ren, cx,cy,r);   // filled
gfx_triangle     (ren, ...);        gfx::triangle     (ren, ...);       // outline
gfx_fill_triangle(ren, ...);        gfx::fill_triangle(ren, ...);       // filled
```

**Transparency:** the `a` in `set_color` only works once blending is on, and SDL3
starts with it off. Both examples turn it on right after creating the renderer;
do the same in your own code:

```c
SDL_SetRenderDrawBlendMode(renderer, SDL_BLENDMODE_BLEND);
```

See `examples/c/gfx.h` and `examples/cpp/gfx.hpp` for full per-function docs
and caveats.

## The GPU pipeline example

`examples/cpp-gpu/triangle.cpp` is a different tier from the other two. They
use SDL3's high-level 2D renderer (`SDL_Renderer`); this one uses **`SDL_GPU`**
— SDL3's modern API that abstracts the platform's real graphics API (Metal on
macOS, Vulkan on Linux, Direct3D 12 on Windows) behind one explicit pipeline.
The two APIs are mutually exclusive, so this example shares **no** code with
`gfx`.

It is the canonical "hello triangle": create a GPU device → compile a vertex +
fragment shader → build a graphics pipeline → per frame, record a command
buffer, run a render pass, submit. The scene is one triangle with red/green/
blue corners blended across its face by the rasterizer.

Things worth knowing:

- **It carries its shaders in two formats** and picks the one the device reads.
  Metal gets Metal Shading Language (MSL) source from strings in `triangle.cpp`,
  compiled at runtime. Vulkan gets SPIR-V from `triangle_spirv.h`, which is
  generated ahead of time and committed. Either way a normal build needs **no
  shader compiler** — installing SDL3 is enough.
- **Editing the shaders?** Change the MSL string *and* the matching file in
  `examples/cpp-gpu/shaders/`, then run `make gpu-spirv` (needs glslang).
- **No vertex buffer.** The three vertices are baked into the vertex shader and
  selected by `[[vertex_id]]`, keeping the focus on the pipeline itself rather
  than GPU resource upload.
- **NULL swapchain is normal, not an error.** `SDL_WaitAndAcquireGPUSwapchainTexture`
  can succeed but yield a NULL texture, for example while the window is
  minimized. The example skips drawing that frame but still submits the command
  buffer.
- **It always needs a GPU driver**, and it cannot run on SDL's invisible `dummy`
  video driver (`SDL_VIDEO_DRIVER=dummy`): creating the device fails there. The
  2D examples have neither restriction.
- **Resize needs no pipeline rebuild** — SDL recreates the swapchain for you.

Run it with `make run-gpu`.

## The cross-platform shaders example

`examples/cpp-gpu-shadercross/triangle_shadercross.cpp` draws the same gradient
triangle as `cpp-gpu/`, but solves a problem that example only works around:
it carries a separate copy of each shader for Metal and for Vulkan, which gets
painful beyond a couple of shaders. This one uses
[**SDL_shadercross**](https://github.com/libsdl-org/SDL_shadercross)
— SDL's official shader cross-compiler — to turn one SPIR-V shader into the
right native format (SPIR-V, MSL, DXIL) on every backend.

The flow inside `SDL_AppInit` is just three function calls (shown for
`--mode runtime`; the default mode loads the SPIR-V bytes from disk instead):

```
HLSL source string  ──►  SDL_ShaderCross_CompileSPIRVFromHLSL ──►  SPIR-V bytes
                                                                       │
                                                                       ▼
                                          SDL_ShaderCross_CompileGraphicsShaderFromSPIRV
                                                                       │
                                            (silently transpiles to MSL/DXIL if needed)
                                                                       │
                                                                       ▼
                                                                 SDL_GPUShader *
```

Two modes are selectable from the command line so you can compare the offline
workflow that real games ship with against the runtime convenience layer:

- `./demo_gpu_shadercross` (default `--mode spirv`) — loads pre-compiled
  `.spv` files from `shaders/build/`, which `make shaders` compiles from the
  `.glsl` sources. Works on any shadercross install.
- `./demo_gpu_shadercross --mode runtime` — embedded HLSL is compiled to
  SPIR-V at startup via `SDL_ShaderCross_CompileSPIRVFromHLSL`. Requires
  shadercross built with DXC (see the sibling README for the DXC install
  steps on macOS).

This and the bgfx examples below are the **two examples with dependencies
beyond `brew install sdl3`** — SDL_shadercross is not in Homebrew, you build
it from source. The trade is explained, with macOS-specific build steps, in
[examples/cpp-gpu-shadercross/README.md](examples/cpp-gpu-shadercross/README.md).
Both the Makefile and CMake detect shadercross at configure time and skip this
target cleanly when it is absent — so the three core demos keep building on a
vanilla SDL3-only machine.

Run it with `make run-shadercross`. It compiles the GLSL sources to SPIR-V first
if needed, using `glslangValidator`. (Starting from HLSL needs DXC, which isn't
bundled — see the sibling README's *Advanced* section to enable that.)

## The bgfx examples

`examples/cpp-bgfx/` re-implements the same hello-triangle as `cpp-gpu/`, but
on top of [**bgfx**](https://github.com/bkaradzic/bgfx) instead of SDL_GPU.
The folder contains **two** demos so the SDL3↔bgfx wiring and the GPU
pipeline-building can be taught separately:

- **`demo_bgfx`** (`hello_bgfx.cpp`) — the wiring demo. SDL3 window → native
  handle handoff → bgfx init → per-frame `setViewClear` / `touch` / `frame`,
  plus the bgfx debug-text overlay so you can see the active backend
  ("renderer: Metal") on screen. No shaders, no buffers — focused on the
  genuinely new thing: integrating bgfx with SDL3.
- **`demo_bgfx_triangle`** (`triangle_bgfx.cpp`) — the full hello-triangle.
  Same wiring + a `bgfx::VertexLayout`, vertex/index buffers, and offline-
  compiled shader bytecode loaded via `bgfx::createShader` /
  `bgfx::createProgram`. Diff against `cpp-gpu/triangle.cpp` to see how the
  two GPU abstractions feel side by side.

bgfx ships its own shader compiler (`shaderc`) and its own `.sc` shader
dialect — so the triangle demo's shaders live as `.sc` files in
`examples/cpp-bgfx/shaders/`, get compiled to per-renderer bytecode by
`make bgfx-shaders`, and are loaded as `.bin` files at runtime. Same offline-
compile philosophy as `make shaders` for the shadercross example.

Like `cpp-gpu-shadercross`, the bgfx example has a dependency beyond
`brew install sdl3`: bgfx isn't in Homebrew, so it's built from source via
the [`bgfx.cmake`](https://github.com/bkaradzic/bgfx.cmake) wrapper repo.
The setup (`git clone` → configure → build → install) is documented in
[examples/cpp-bgfx/README.md](examples/cpp-bgfx/README.md). bgfx changes its API
often, so use the version pinned there: both the Makefile and CMake skip the
bgfx targets, with a note saying why, when bgfx is absent or too old.

Run them with `make run-bgfx` and `make run-bgfx-triangle`. These two are
macOS-only.

## Recipes

[**SDL3 Recipes**](https://digster.github.io/sdl3-tuts/) is a companion website
([source](https://github.com/digster/sdl3-tuts)) that teaches SDL3 step by step.
Its 2D and 3D recipes are complete programs that you paste into this template:

| Track | Paste the listing over | Then run |
|---|---|---|
| [2D](https://digster.github.io/sdl3-tuts/2d/) | `examples/cpp/callbacks.cpp` | `make run-cpp` |
| [3D](https://digster.github.io/sdl3-tuts/3d/) | `examples/cpp-gpu/triangle.cpp` | `make run-gpu` |

Each track's page has the full setup steps. The site also has a bgfx track, which
uses its own small CMake project instead of this template.

> The site compiles its recipes against this repo's `main` branch. Before
> renaming anything under `examples/`, a `gfx::` function or a `run-*` target,
> check that the recipes still build.

## Testing

```sh
make test     # needs only SDL3: no window, no GPU
make smoke    # opens each demo for 120 frames: needs a display and a GPU driver
```

`make test` checks that:

- the C and C++ `gfx` copies draw identical pixels, blending works as documented,
  and circle outlines are even (`tests/gfx_test.cpp`);
- objects don't jump after the app freezes (`tests/stall_test.cpp`);
- every demo rejects bad command-line arguments (`tests/cli_test.sh`);
- the HLSL embedded in the shadercross demo matches its `.hlsl` files
  (`tests/hlsl_sync_test.sh`).

GitHub Actions runs both on Linux and macOS for every push, and builds and runs
the bgfx demos on macOS (`.github/workflows/ci.yml`).

## Customising

- **Want a C++ traditional-loop or a C callback variant?** Copy the whole
  `examples/c` or `examples/cpp` folder (it is self-contained — gfx + the
  example), swap the loop style, and add a target. Makefile: add a rule
  mirroring the existing ones (compile that folder's `gfx` plus its example,
  no shared object). CMake: one `add_executable(... that_folder/gfx.* the
  example)` + `target_include_directories(... that_folder)` +
  `target_link_libraries(... SDL3::SDL3)`.
- **Extending the GPU example?** Next steps from `triangle.cpp`, in order of
  effort: add a vertex buffer + transfer buffer (real geometry instead of
  `[[vertex_id]]`); add a uniform buffer (`SDL_PushGPUVertexUniformData`) to
  animate it per frame; add a depth texture for 3D. The folder is
  self-contained — copy it out and grow it like the others.
- **Want the shadercross example to render something other than the triangle?**
  Edit `shaders/triangle.{vert,frag}.glsl`: those are what the default mode
  runs, and `make run-shadercross` recompiles them for you. If you also use the
  HLSL paths, make the same change in `shaders/triangle.{vert,frag}.hlsl` (for
  `make shaders-hlsl`) and in the HLSL strings in `triangle_shadercross.cpp`
  (for `--mode runtime`). The `SDL_ShaderCross_ReflectGraphicsSPIRV` API
  is what you would call if you add uniform buffers or samplers and want the
  binding counts discovered automatically rather than hand-typed.
- **Resolution / title:** edit the `SDL_CreateWindowAndRenderer(...)` call in
  the 2D examples, or the `SDL_CreateWindow(...)` call in the GPU example.
- **Frame pacing:** the 2D examples enable vsync (`SDL_SetRenderVSync`); if a
  display/driver doesn't honour it the loop may run uncapped — add a frame cap
  (e.g. `SDL_DelayNS`) if you see that. The GPU example paces itself via
  `SDL_WaitAndAcquireGPUSwapchainTexture` (it blocks until a frame is ready).

## Notes & gotchas

- **Cap your time step.** Both 2D examples limit `dt` to 0.05 s. Without that,
  anything that freezes the app (a breakpoint, a sleeping laptop) makes objects
  jump by the whole missing time on the next frame.
- **SDL3 ≠ SDL2.** `SDL_Init` / `SDL_CreateWindowAndRenderer` return `bool`
  (`true` = success — the opposite of SDL2's `0`). Render primitives take
  `float` and use `SDL_FRect`.
- **Retina / high-DPI.** The window is created *without*
  `SDL_WINDOW_HIGH_PIXEL_DENSITY`, so render coordinates match window points
  1:1 and the examples stay simple. If you later enable high-DPI, query
  `SDL_GetRenderOutputSize` for the true pixel size.
- **Troubleshooting `make`:** if you see `ERROR: SDL3 not found by
  pkg-config`, install SDL3 (see *Prerequisites*). If CMake's `find_package(SDL3)` fails,
  ensure Homebrew's prefix is on CMake's search path (it is by default on
  Apple Silicon at `/opt/homebrew`).

## License

MIT — see [LICENSE](LICENSE).
