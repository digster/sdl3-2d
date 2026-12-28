# Prompts

## 2026-05-17 — Initial SDL3 2D template

- Set up a basic SDL3 template with a game loop for my mac which I can use
- Bootstrap a basic display pipeline and input
- Also add a few basic shape/drawing functions that I can use to display them
- If you need to install anything on the Mac, let me know, I will install it
  manually
- It needs to support C and C++ both

Follow-up clarifications during planning:

- Make sure the code is well documented by comments so it's easier to
  understand.
- Use a Makefile for building, running, debugging, etc.
- Show examples for both build systems (Makefile + CMake).

Decisions reached: ship both loop styles as separate examples (C traditional
loop + C++ callbacks), SDL3 installed via Homebrew, shared `extern "C"` draw
helper consumed by both languages.

## 2026-05-19 — Split into two fully independent C / C++ examples

- In the current structure the C++ code calls the C code. Is it possible to
  have two separate parallel examples, one in C++ and one in C, without any
  interdependency?

Decisions reached (the previous shared-object design is replaced, not kept):

- Each example gets its **own** gfx in its own language: `examples/c/`
  (`gfx.c`/`gfx.h`, plain C, `gfx_` prefix) and `examples/cpp/`
  (`gfx.cpp`/`gfx.hpp`, idiomatic C++ — a `gfx::` namespace, no `extern "C"`).
- **One top-level build** (single Makefile + CMakeLists) but with **fully
  independent targets**: separate object trees, per-folder include paths, no
  shared `gfx.o`/library.
- The `extern "C"` / "zero duplicated source" interop demonstration is
  **replaced**; ~135 lines of gfx are duplicated on purpose so either folder
  is copy-paste independent. ARCHITECTURE.md / README.md rewritten to teach
  the new "two standalone starters" story.

## 2026-05-19 — Fix SDL3 red squiggles / phantom errors in VS Code

- In VS Code on my mac, for anything SDL related, I keep seeing red lines and
  errors (everything runs fine, only an issue in the editor). How do I solve
  it? (Screenshot: `Unknown type name 'SDL_Renderer' clang(unknown_typename)`.)

Decisions reached:

- Root cause: the editor's clangd parses files with no flags, so
  `<SDL3/SDL.h>` doesn't resolve. Build is unaffected.
- Fix via a CMake-generated `compile_commands.json` (primary), plus ship a
  static `.clangd.old` zero-build fallback (renamed by hand if wanted).
- "Not sure" which extension → configure both (clangd default with the
  Microsoft engine disabled; `c_cpp_properties.json` as the documented
  fallback), commit `.vscode/` so the template is correct on clone.

## 2026-05-19 — Add a C++ SDL_GPU graphics-pipeline example

- Add a C++ example demonstrating a basic SDL3 graphics pipeline which
  abstracts the underlying GPU
- Add it as a separate C++ example
- It should be well commented

Decisions reached during planning:

- It is the SDL_GPU "hello triangle": create device → compile shaders → build
  graphics pipeline → per-frame command buffer / render pass / swapchain.
- Shaders are embedded MSL strings (Metal backend compiles at runtime) so the
  template keeps its "just `brew install sdl3`, no toolchain" promise.
- SDL callback loop (consistent with `examples/cpp/callbacks.cpp`); minimal
  static triangle with vertices baked into the vertex shader (no vertex/
  transfer buffers) — tightest focus on the pipeline itself.
- New `examples/cpp-gpu/` folder, single self-contained `triangle.cpp`, its
  own build target/object tree; shares no source and does not use `gfx`.

## 2026-05-20 — Cross-platform shaders via SDL_shadercross

- I want a separate C++ example which demonstrates shaders made to target for
  different platforms using shadercross
- Make sure the example is well documented

Decisions made interactively during planning:

- Demo scope: runtime API + offline CLI side-by-side (so the example shows
  both `SDL_ShaderCross_CompileSPIRVFromHLSL` at startup AND a `make shaders`
  build target driving the `shadercross` CLI to emit inspectable
  SPIRV/MSL/DXIL artifacts).
- Build dependency strategy: optional — both Makefile and CMake detect
  shadercross at configure time and skip the new target cleanly when missing,
  so the other three examples keep their "just `brew install sdl3`" promise.
- Docs strategy: add a new recipe `docs/3d/13-shadercross-in-practice.html`
  (rather than rewriting recipe 02), with cross-links from recipe 02
  ("See also") and recipe 12 (footer "next").

Resulting in: new `examples/cpp-gpu-shadercross/` folder
(`triangle_shadercross.cpp` + parallel `.hlsl` and `.glsl` shader sources +
sibling `README.md`), Makefile/CMake updates for optional detection, and the
new recipe 13.

## 2026-12-28 — In-depth analysis for improvements

- Do an in-depth analysis for any improvements.

Outcome: analysis only, no code changed. Findings and how each was checked are
in `memory/2026-12-28.md`.

## 2026-12-28 — Cross-check against outside feedback

- I got some feedback on this repo while working on another repo. See if you
  missed any points. (Two screenshots: bgfx examples, bgfx README, main README,
  leftover submodule, Mac-only `triangle.cpp`.)

Outcome: checked each point, no code changed. Results are appended to
`memory/2026-12-28.md`.

## 2026-12-28 — Fix everything

- Fix everything. (In reply to: "Should I fix everything from both lists,
  including making the triangle demo run on Linux?")

Decisions reached:

- bgfx demos target `v1.178.9699-627`, the version the SDL3 Recipes site uses.
  The broken submodule entry is deleted, not repaired. They stay macOS-only.
- `cpp-gpu/` now carries a committed, generated SPIR-V copy of its shaders, which
  relaxes the old "MSL only" rule but keeps "no shader compiler needed to build".
- Release programs stay in `build/`; debug ones go to `build/debug/` and CMake's to
  `<build>/bin/`.
- File paths, `gfx` signatures and `run-*` targets are unchanged, because the
  SDL3 Recipes site depends on them.

## 2026-12-28 — Open a pull request

- Open pull request. (To merge the fixes above into `main`.)
