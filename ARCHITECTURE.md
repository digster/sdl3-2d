# Architecture

This document is the "big picture" — read it before diving into files.

## Goal

A minimal, reusable SDL3 starter for macOS and Linux shipped as **five fully
independent examples**, each isolating exactly one thing to learn. The first
three need only SDL3 (the "core" demos); the last two are optional:

- **`examples/c/`** — C, a hand-written `while` game loop, 2D renderer.
- **`examples/cpp/`** — C++, the SDL3 callback loop, 2D renderer.
- **`examples/cpp-gpu/`** — C++, the lower-level `SDL_GPU` API: a basic
  graphics pipeline on Metal or Vulkan. Both shader formats are embedded, so
  no extra tooling is needed to build it.
- **`examples/cpp-gpu-shadercross/`** — C++, the same pipeline but with
  **cross-platform shaders**: one SPIR-V input (compiled from GLSL at build
  time, or from HLSL at runtime), which `SDL_shadercross` translates to
  whatever the device's backend natively wants (MSL/SPIRV/DXIL).
- **`examples/cpp-bgfx/`** — C++, the *same hello-triangle* as `cpp-gpu/`
  rendered through [bgfx](https://github.com/bkaradzic/bgfx) instead of
  SDL_GPU. Two binaries from one folder: a clear-and-debug-text wiring
  demo (`hello_bgfx.cpp`) and the full triangle (`triangle_bgfx.cpp`) with
  `.sc` shaders compiled offline by bgfx's `shaderc`. macOS-only.

It is intentionally tiny: a base to copy into future experiments, not a
framework. The first two demonstrate the two SDL3 game-loop styles on the
high-level 2D renderer; the third drops a tier to show the GPU-pipeline
machinery (it does not use the 2D renderer or `gfx` at all — the two APIs are
mutually exclusive); the fourth keeps the same render pipeline but swaps the
shader-acquisition path for the portable one a real cross-platform engine
ships with; the fifth swaps the *entire GPU layer* — SDL_GPU out, bgfx in —
so the SDL3↔bgfx integration and bgfx's distinctly different lifecycle
(views, no command buffers, its own shader pipeline) can be compared
head-to-head with the SDL_GPU triangle.

The defining decision: **the examples share no source.** Any folder can be
copied out on its own and built with nothing else present. The ~135 lines of
drawing helpers are *deliberately duplicated* between `c/` and `cpp/` (once in
C, once in idiomatic C++); the three GPU-tier examples (`cpp-gpu/`,
`cpp-gpu-shadercross/`, `cpp-bgfx/`) are each self-contained — single-file
where possible, two-file in `cpp-bgfx/` because the wiring is taught first.
Independence — not code reuse — is the property this template teaches.

## Component map

```
examples/c/             examples/cpp/           examples/cpp-gpu/     examples/cpp-gpu-shadercross/    examples/cpp-bgfx/
  gfx.h (C API + ref)     gfx.hpp (C++ API+ref)   triangle.cpp           triangle_shadercross.cpp         hello_bgfx.cpp + triangle_bgfx.cpp
  gfx.c (compiled as C)   gfx.cpp (as C++)          MSL strings +          shaders/*.glsl compiled          shaders/*.sc compiled offline
  traditional.c           callbacks.cpp             triangle_spirv.h;      offline (HLSL optional);         via bgfx's shaderc;
  (main()+while loop)     (SDL drives SDL_App*)     no gfx                 no gfx                           no gfx; bgfx replaces SDL_GPU
        │                       │                         │                         │                              │
        ▼                       ▼                         ▼                         ▼                              ▼
  build/demo_traditional  build/demo_callbacks      build/demo_gpu          build/demo_gpu_shadercross     build/demo_bgfx + demo_bgfx_triangle
  (2D renderer)           (2D renderer)             (SDL_GPU pipeline)      (SDL_GPU + SDL_shadercross,    (bgfx pipeline, OPTIONAL —
                                                                             OPTIONAL — skipped cleanly     skipped cleanly if bgfx not
                                                                             if shadercross not installed)  usable at BGFX_PREFIX)
```

There is **no arrow between the columns.** `examples/c/` is compiled and
linked entirely by the C compiler; the four C++ folders entirely by the C++
compiler, each with its own private include path so no folder can see another.
The only thing the five share is that all call the same plain-C **SDL3**
library — which is exactly why each scene can be expressed with no shared
code. The three GPU-tier examples notably do **not** include `gfx`: they use
`SDL_GPU` or bgfx, a different rendering subsystem from the 2D renderer the
other two use. The shadercross and bgfx examples each additionally depend on
their own off-Homebrew library — those two links are the **two exceptions**
to the brew-only-deps rule (see *conventions* below); both are optional and
independently detected.

> Contrast with C's prefix convention: the C copy disambiguates names with a
> `gfx_` prefix (`gfx_circle`); the C++ copy uses a `gfx` **namespace**
> (`gfx::circle`) — each language's native way to scope an API. This pairing is
> itself part of what the template demonstrates.

## Data / control flow

The two **2D-renderer** examples follow the same conceptual lifecycle; only
*who drives it* differs:

```
init SDL ─► create window+renderer ─► enable vsync + blending
   ─► [ pump events ─► update with dt ─► clear ─► draw ─► present ] (repeat)
   ─► destroy renderer/window ─► SDL_Quit
```

- **`examples/c/traditional.c`** owns `main()` and the `while (running)` loop
  explicitly. You can see every step. Quitting is a `bool` flip.
- **`examples/cpp/callbacks.cpp`** defines `SDL_MAIN_USE_CALLBACKS` and
  implements `SDL_AppInit / SDL_AppEvent / SDL_AppIterate / SDL_AppQuit`. SDL
  owns the loop and calls those. Per-app state is a heap C++ `AppState` whose
  pointer SDL threads back through every callback (`appstate`) — no globals.
  Quitting is returning `SDL_APP_SUCCESS`. The callback runtime calls
  `SDL_Quit()` itself *after* `SDL_AppQuit`, so the app must destroy its own
  window/renderer but must **not** call `SDL_Quit()`.

`dt` is capped at 0.05 s in both. A breakpoint or a sleeping laptop would
otherwise produce one huge step that throws objects across the screen.

The callback model is the SDL3-recommended one because it is what makes the
same code portable to environments that won't let you own the main loop
(Emscripten/web, iOS).

**`examples/cpp-gpu/triangle.cpp`** uses the same callback *loop* but a
different *render* lifecycle, because `SDL_GPU` records commands instead of
executing them immediately like the 2D renderer:

```
init SDL ─► create GPU device ─► create window ─► claim window (swapchain)
   ─► compile vertex+fragment shaders ─► build graphics pipeline (once)
   ─► [ acquire command buffer ─► acquire swapchain texture
        ─► (if non-NULL) begin render pass ─► bind pipeline ─► draw 3 verts
            ─► end render pass
        ─► submit command buffer ] (repeat)
   ─► release pipeline/window/device ─► destroy window
```

Two facts shape this path:

- **The pipeline is immutable and built once** in `SDL_AppInit`; each frame
  only *binds* it. A window resize does **not** rebuild it — SDL recreates the
  swapchain transparently.
- **A NULL swapchain texture is a normal outcome, not an error.**
  `SDL_WaitAndAcquireGPUSwapchainTexture` can return success yet hand back NULL
  (e.g. while the window is minimized). The frame then skips the render pass but
  **still submits** the command buffer.

The shaders exist twice: MSL source as strings in `triangle.cpp` for Metal, and
SPIR-V in `triangle_spirv.h` for Vulkan. `create_shader()` asks the device which
format it reads and picks one. The header is generated from `shaders/*.glsl` by
`make gpu-spirv` and **committed**, which is what keeps glslang out of the normal
build.

Like `callbacks.cpp`, it must **not** call `SDL_Quit()` (the
`SDL_MAIN_USE_CALLBACKS` runtime does that after `SDL_AppQuit`); it releases
its GPU objects through the device.

**`examples/cpp-gpu-shadercross/triangle_shadercross.cpp`** runs the **same
render lifecycle** as `cpp-gpu/triangle.cpp` (acquire command buffer → acquire
swapchain → render pass → submit, with identical NULL-swapchain handling), but
swaps in a different **shader-acquisition lifecycle** in front of pipeline
creation:

```
SDL_ShaderCross_Init()
  ─► (mode SPIRV, default) .spv file on disk   ─► SDL_LoadFile
  ─► (mode RUNTIME)        HLSL source string  ─► SDL_ShaderCross_CompileSPIRVFromHLSL
  ─► SDL_ShaderCross_CompileGraphicsShaderFromSPIRV (transpiles inside to MSL /
                                                     DXIL when needed)
  ─► SDL_GPUShader * ─► SDL_CreateGPUGraphicsPipeline
                                                       …same per-frame loop…
  ─► SDL_ShaderCross_Quit() in SDL_AppQuit (paired with the Init above; called
                                            even on early-fail paths)
```

The pivotal API is `SDL_ShaderCross_CompileGraphicsShaderFromSPIRV` — it takes
SPIR-V and returns a shader in whatever format the device actually wanted, so
the rest of the file never has to branch on the GPU backend. This is what makes
*one* shader source viable on Metal, Vulkan and D3D12. (This repo happens to
carry that source in two languages, GLSL and HLSL, only to demonstrate both
toolchains.)
The `--mode runtime|spirv` flag exists only to let the same example show both
where the SPIR-V can come from (embedded source compiled at startup vs.
pre-built bytecode loaded from disk).

**`examples/cpp-bgfx/`** swaps out the **entire GPU layer**. SDL3 still owns
the window, input and main loop; bgfx (not SDL_GPU) drives the GPU. The
lifecycle has a different shape than either SDL_GPU example:

```
SDL_Init ─► SDL_CreateWindow
   ─► bgfx::renderFrame()                    (BEFORE init — single-threaded mode)
   ─► describe_window(): fill a bgfx::SwapChain with
          nwh = NSWindow* via SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, width, height
   ─► bgfx::Init{ .type      = RendererType::Count,
                  .reset     = BGFX_RESET_VSYNC,
                  .swapChain = that SwapChain }
   ─► bgfx::init(init)
   ─► bgfx::setViewClear(0, …)               (view 0 = backbuffer)
   ─► (triangle only) declare VertexLayout, createVertexBuffer / IndexBuffer,
                      createShader from on-disk .bin × 2, createProgram
   ─► [ on resize: describe_window() again, bgfx::reset(BGFX_RESET_VSYNC, &sc)
        bgfx::setViewRect(0, 0,0, w,h)
        (triangle) setVertexBuffer + setIndexBuffer + setState + submit(0, prog)
        (hello)    bgfx::touch(0)            (no-op so the clear runs)
        bgfx::dbgTextPrintf(…)               (debug overlay)
        bgfx::frame() ]                      (flush & present)
   ─► (triangle) destroy(prog/vbh/ibh)
   ─► bgfx::shutdown() ─► SDL_DestroyWindow
```

Three things distinguish this from SDL_GPU:

- **No command buffers, no render-pass scope.** bgfx records draws as they
  arrive and batches them inside `bgfx::frame()`. The lifecycle is shorter,
  and view state (clear color, rect, framebuffer) is sticky across frames.
- **`bgfx::renderFrame()` before `bgfx::init()` opts into single-threaded
  mode.** Without it, bgfx spawns its own render thread that owns the GPU —
  which conflicts with SDL3's "everything on main thread" expectation on
  macOS and complicates shutdown ordering. The pre-init call is bgfx's
  documented single-threaded opt-in. Skip it at your peril.
- **Shaders go through bgfx's own pipeline.** bgfx ships a `.sc` dialect
  (extended GLSL) and a `shaderc` CLI that compiles to per-backend bytecode.
  `examples/cpp-bgfx/shaders/*.sc` → `shaders/build/metal/*.bin` (Metal on
  macOS) is the offline step, driven by `make bgfx-shaders`. The triangle
  binary loads those `.bin` blobs with `SDL_LoadFile` → `bgfx::copy` →
  `bgfx::createShader` → `bgfx::createProgram`.

The two demos in the folder are intentionally graduated: `hello_bgfx.cpp`
teaches the wiring with no shader pipeline at all (its per-frame body is
`setViewRect` + `touch` + `dbgTextPrintf` + `frame`); `triangle_bgfx.cpp`
keeps every line of that wiring identical and layers the buffer/program
machinery on top. Diff the two side-by-side to see the additions in
isolation.

## Build architecture (two paths, both keep the examples disjoint)

| | Makefile (primary) | CMake (alternative) |
|---|---|---|
| SDL3 discovery | `pkg-config --cflags/--libs sdl3` | `find_package(SDL3 CONFIG)` |
| Best for | quick CLI use, smallest setup | IDEs, larger/multi-platform growth |
| Programs land in | `build/` (release), `build/debug/` (`DEBUG=1`, `debug-*`) | `<build dir>/bin/` |
| Compiled shaders | built automatically by the `run-*` targets | not built; run `make shaders` / `make bgfx-shaders` |

The three output locations are separate on purpose. Make does not notice changed
compiler flags, and it treats any newer file at a target's path as up to date. When
these shared a directory, `make DEBUG=1` did nothing after a release build,
`make run-c` after `make debug-c` ran the debug program, and `make` accepted
CMake's binaries as its own. Release programs stay directly in `build/` because the
SDL3 Recipes site refers to those paths.

In both, a program's entry point comes from including `<SDL3/SDL_main.h>` in the
one file that defines `main()` or the callbacks. SDL3 has no separate SDL_main
library to link.

Both build systems compile each example **only from its own folder**, with
that folder as the sole project include path (`-Iexamples/c` /
`-Iexamples/cpp` / `-Iexamples/cpp-gpu` / `-Iexamples/cpp-gpu-shadercross` /
`-Iexamples/cpp-bgfx`), into separate object trees (`build/c/`, `build/cpp/`,
`build/cpp-gpu/`, `build/cpp-gpu-shadercross/`, `build/cpp-bgfx/`). There is
no shared object and no shared library — removing any one folder cannot break
the others.

The **two optional targets** (shadercross, bgfx) are independently
conditionally included:

- *shadercross* — detected via `pkg-config --exists sdl3-shadercross` (Make)
  or `find_package(SDL3_shadercross CONFIG QUIET)` (CMake).
- *bgfx* — macOS only, looked up at `BGFX_PREFIX` (defaults to
  `third_party/bgfx-install/install`, which is git-ignored; set it on the make
  command line, with CMake's `-D`, or as an environment variable). Both build
  systems also read `BGFX_API_VERSION` from its headers and skip an install that
  is too old, because bgfx's C++ API changes often and the alternative is a wall
  of compiler errors. The triangle demo additionally needs `shaderc`, which bgfx
  can be built without; the hello demo builds either way.

If an optional dependency is missing, the build proceeds without it and a note
says why. The three core demos (`c/`, `cpp/`, `cpp-gpu/`) always build on a
machine that only has SDL3.

Checks for a shader compiler sit *inside* the recipes that use it, not in a phony
prerequisite: phony prerequisites run every time, which would demand the compiler
even when the compiled shaders already exist.

Proving independence directly: `cd examples/cpp-gpu && clang++ -std=c++17
triangle.cpp $(pkg-config --cflags --libs sdl3)` builds the GPU demo with the
other folders literally invisible (and likewise for `c/` and `cpp/`;
`cpp-gpu-shadercross/` also needs `pkg-config --cflags --libs sdl3-shadercross`,
and `cpp-bgfx/` the flags in the Makefile's `BGFX_CXXFLAGS` and `BGFX_LIBS`).
Built that way, the last two look for their compiled shaders in `shaders/build/`
below the current directory; both build systems instead pass an absolute
`SHADER_DIR`, so the demos can be started from anywhere.

## Testing

| Command | Checks | Needs |
|---|---|---|
| `make test` | drawing, time step, command line, shader copies in sync | SDL3 only (runs on SDL's `dummy` video driver) |
| `make smoke` | every built demo opens, renders 120 frames and exits 0 | a display and a GPU driver |

- `tests/gfx_test.cpp` links **both** `gfx` copies and compares their pixels in a
  memory surface. This is what enforces the "keep the two copies identical"
  convention below.
- `tests/stall_test.cpp` runs the real 2D demo sources with a fake clock that
  skips ten seconds. The Makefile redirects a few names with `-D` flags, so the
  demos contain no test hooks.
- `tests/cli_test.sh` and `tests/hlsl_sync_test.sh` are plain `sh`.
- Unlike the examples, `tests/` may look across folders.

The GPU demos cannot run on the `dummy` driver: SDL refuses to create a GPU
device there, before any swapchain exists.

`.github/workflows/ci.yml` runs both commands, plus the CMake build, on Linux
(software Vulkan) and macOS (Metal). A separate macOS job installs the pinned
bgfx following `examples/cpp-bgfx/README.md` and runs its demos. Nothing in CI
covers shadercross, Windows, or real GPUs on Linux.

## Downstream: the SDL3 Recipes site

[digster/sdl3-tuts](https://github.com/digster/sdl3-tuts) tells readers to paste
its recipes over `examples/cpp/callbacks.cpp` and `examples/cpp-gpu/triangle.cpp`,
and its CI compiles them against this repo's `main` branch. These are therefore a
public interface:

- the paths of those two files, of `examples/cpp/gfx.{hpp,cpp}` and of
  `examples/cpp-gpu-shadercross/shaders/triangle.{vert,frag}.glsl`;
- every `gfx::` signature, and what it draws;
- `make run-cpp`, `make run-gpu`, `make run-shadercross` and
  `./build/demo_gpu_shadercross`.

To check a change, clone the site next to this repo and follow "Checking the
listings" in its `ARCHITECTURE.md`.

**Editor IntelliSense is a third, read-only consumer of the build, not part
of it.** A language server parses files with no flags and so can't resolve
`<SDL3/SDL.h>`. `make compdb` reuses the CMake path purely to emit a
`compile_commands.json` (CMake's `CMAKE_EXPORT_COMPILE_COMMANDS`) into
`build/cmake/`, symlinked to the repo root where clangd auto-discovers it —
each file then gets the *same* per-folder include path the build uses, so the
per-folder isolation holds in the editor too. `.vscode/` (clangd default, Microsoft
C/C++ fallback) and a `.clangd` with the Homebrew include path (for editing without
the database) are committed so the template is correct on clone; the generated DB
itself is git-ignored (machine-specific absolute paths).

## Project-specific conventions

- **Coordinates are `float` everywhere.** SDL3's 2D API is float-native;
  passing floats straight through avoids lossy int↔float round-trips.
- **"Set colour, then draw."** No draw function takes a colour; they all use
  the renderer's current draw colour. The filled-triangle helper internally
  converts that 0–255 colour to the 0.0–1.0 `SDL_FColor` that
  `SDL_RenderGeometry`'s `SDL_Vertex` requires, so the convention holds
  uniformly.
- **The two gfx copies are kept behaviourally identical on purpose.** If you
  change an algorithm, change it in *both* `examples/c/gfx.c` and
  `examples/cpp/gfx.cpp` (this duplication is the cost of independence and is
  intentional — do not "DRY" it back into a shared file).
- **Blending is switched on in the demos' startup code, not inside `gfx`.** SDL3
  renderers start with it off, which silently ignores alpha. Programs that bring
  their own renderer, like the SDL3 Recipes, make that choice themselves.
- **`--frames N` is strict.** N must be a whole number of at least 1, and unknown
  arguments are errors. Ignoring a typo would leave an unattended run hanging.
  Arguments are checked before SDL starts, so this is testable without a GPU.
- **Window size is queried each frame** in the 2D examples, not hardcoded, so
  animation stays correct after a resize.
- **Building `cpp-gpu/` must never need a shader compiler.** That is why the
  Metal shaders are source strings (Metal compiles them at runtime) and the
  Vulkan ones are committed as generated SPIR-V. It preserves the "just install
  SDL3" promise for that example. Keep it that way. The price is that a shader
  edit has to be made in both the MSL string and the `.glsl` file, followed by
  `make gpu-spirv`.
- **The `cpp-gpu-shadercross/` example is the one intentional exception** to
  the brew-only-deps rule above. It depends on `SDL_shadercross` (built from
  source on macOS — Homebrew has no formula yet), plus `glslang`
  (`brew install glslang`) for `make shaders`. Both build systems detect
  shadercross optionally and skip the target when missing. The three core
  examples remain build-clean on a vanilla SDL3-only machine — verify with
  `pkg-config --exists sdl3-shadercross || make` (the three demos build,
  shadercross note prints, exit 0). Do not promote shadercross into a hard
  prerequisite for the rest of the repo.
- **The shadercross shaders exist in three places:** `.glsl` (what the default
  workflow compiles), `.hlsl` (for `make shaders-hlsl`) and HLSL strings in the
  `.cpp` (for `--mode runtime`). Change all three together; `make test` checks
  that the last two match.
- **`SDL_ShaderCross_CompileSPIRVFromHLSL` requires DXC** (Microsoft's
  DirectX Shader Compiler), which is *not* bundled with shadercross on
  macOS. So `--mode runtime` and `make shaders-hlsl` are the "advanced"
  paths — they need a separate DXC install. The default `--mode spirv` and
  `make shaders` path uses `glslangValidator` on the sibling `.glsl` files
  and works on any shadercross build. The cross-platform-dispatch part of
  the example (`SDL_ShaderCross_CompileGraphicsShaderFromSPIRV`) uses
  SPIRV-Cross, which always ships with shadercross — that part never needs
  DXC. Document this distinction; do not regress it.
- **In the GPU example a NULL swapchain texture must still submit the command
  buffer.** It is a valid no-draw frame (e.g. minimized), not an error.
- **The GPU example is exempt from the `gfx` conventions above** — it uses
  `SDL_GPU`, not the 2D renderer, so no `gfx`, no "set colour then draw", no
  shared drawing code.
- **`examples/cpp-bgfx/` is the second intentional exception** to the
  brew-only-deps rule. It depends on bgfx (built from source via
  [`bgfx.cmake`](https://github.com/bkaradzic/bgfx.cmake)) and is detected
  via the `BGFX_PREFIX` variable in both build systems; absence is handled
  identically to shadercross (skip cleanly, friendly note).
- **The bgfx version is pinned** to a bgfx.cmake tag, the same one the SDL3
  Recipes site uses. To move to a newer one, change the tag in
  `examples/cpp-bgfx/README.md` and in the `Makefile` (`BGFX_TAG`, which CI reads
  too). If the examples start using newer API, also raise the minimum in the
  `Makefile` (`BGFX_MIN_API`) and `CMakeLists.txt` (`_bgfx_min_api`).
- **`bgfx::renderFrame()` MUST be called once BEFORE `bgfx::init()`.** It is
  the documented opt-in to bgfx's single-threaded mode. Without it bgfx
  spawns a render thread that fights SDL3's main-thread expectation on
  macOS, complicates shutdown ordering, and makes the example harder to
  reason about. Both `hello_bgfx.cpp` and `triangle_bgfx.cpp` do this; do
  not regress.
- **Keep `varying.def.sc` free of `//` comments.** An earlier bgfx version
  silently dropped declarations that followed one. The currently pinned version
  handled comments fine in a quick test, but the failure is hard to diagnose, so
  the rule stays: declarations only. The narrative comments belong in the `.sc`
  shader files (which use a real C preprocessor) or in the sibling
  `examples/cpp-bgfx/shaders/README.md`.
- **The bgfx examples on macOS compile shaders for Metal only.** Cross-platform
  re-compilation is a one-line `shaderc -p <platform>` swap documented in
  `examples/cpp-bgfx/shaders/README.md`, but the single-platform default
  keeps the focus on the SDL3↔bgfx wiring. `describe_window()` is the other
  macOS-only piece.
- **The Makefile's framework list for bgfx is hand-written** and has to follow
  bgfx.cmake's `cmake/bgfx/bgfx.cmake`; a static library cannot carry it. CMake
  gets the list from bgfx's own package config.
- **Comments explain *why* / the algorithm / SDL3 nuance**, never restate the
  code — this is a learning template.

## Key files to read first

1. `examples/c/gfx.h` — the C API and its contracts.
2. `examples/c/traditional.c` — the explicit lifecycle, fully narrated.
3. `examples/cpp/callbacks.cpp` — the same scene inverted under SDL control.
4. `examples/cpp/gfx.hpp` — the same API expressed idiomatically in C++.
5. Either `gfx.c` / `gfx.cpp` — the shape algorithms (midpoint circle,
   scanline fill, geometry triangle).
6. `examples/cpp-gpu/triangle.cpp` — the separate `SDL_GPU` tier: the
   graphics-pipeline lifecycle, narrated end to end, with embedded shaders.
7. (Optional/advanced) `examples/cpp-gpu-shadercross/triangle_shadercross.cpp` —
   same pipeline, but one shader per stage, translated through
   `SDL_shadercross` for Metal/Vulkan/D3D12.
   Diff against `triangle.cpp` (#6) to see what the cross-platform
   shader-acquisition path adds in isolation. Read its sibling
   [`README.md`](examples/cpp-gpu-shadercross/README.md) first — it covers the
   one-time `SDL_shadercross` install.
8. (Optional/advanced) `examples/cpp-bgfx/hello_bgfx.cpp` — the SDL3↔bgfx
   wiring with no shader pipeline. Teaches the native-window handoff
   (`SDL_PROP_WINDOW_COCOA_WINDOW_POINTER`), the `bgfx::renderFrame()`
   single-threaded-mode opt-in, and the bgfx per-frame lifecycle
   (`setViewClear` / `touch` / `dbgTextPrintf` / `frame`). Read its sibling
   [`README.md`](examples/cpp-bgfx/README.md) first — it covers the
   one-time `bgfx.cmake` install.
9. (Optional/advanced) `examples/cpp-bgfx/triangle_bgfx.cpp` — same wiring
   as #8 plus a full hello-triangle: `bgfx::VertexLayout`, vertex/index
   buffers, offline-compiled `.sc` shaders loaded as `.bin` bytecode at
   runtime. Diff against `cpp-gpu/triangle.cpp` (#6) to see how the same
   scene looks under two different GPU abstractions side by side.
