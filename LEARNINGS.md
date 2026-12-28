# Learnings

Traps that have caused real bugs in this repo. Read this before changing code here.

## SDL3

- **A new renderer ignores alpha.** Its draw blend mode starts as
  `SDL_BLENDMODE_NONE`. Call `SDL_SetRenderDrawBlendMode(r, SDL_BLENDMODE_BLEND)`
  once. Our own header claimed the opposite for months.
- **`SDL_GPU` does not work on the `dummy` video driver.** Creating the device
  fails. For unattended runs use a real display, or on Linux `Xvfb -noreset`
  (without that flag Xvfb restarts when its last client leaves, and the next
  program may fail to connect).
- **Test callback apps with `SDL_MAIN_NOIMPL`.** Renaming `main` with `-Dmain=...`
  does not work, because `SDL_main.h` redefines it. Suppress its `main` and call
  `SDL_EnterAppMainCallbacks` yourself; see `tests/stall_test.cpp`.
- **Don't use `SDL_GetError()` for failures outside SDL.** bgfx never sets it, so
  the message is empty or left over from something unrelated.
- **Filled circles look slightly off on the software renderer** with blending on:
  the top and bottom rows are missing. GPU-backed renderers draw them correctly, so
  this is not a bug in `gfx`.

## C and C++

- **`sqrtf` needs `-lm` on Linux**, though not on macOS. The C example uses
  `SDL_sqrtf`, so it links against SDL3 alone.
- **Mirroring a circle octant draws some pixels twice** (on the axes and diagonals).
  Invisible with opaque colours, obvious with translucent ones.

## Make

- **Changed flags don't trigger a rebuild.** Anything built with different flags
  needs its own output directory, which is why debug builds go to `build/debug/`.
- **A phony prerequisite runs every time**, even an order-only one. Put "is this tool
  installed?" checks inside the recipe that uses the tool, or they fail builds that
  don't need it.

## bgfx and git

- **bgfx's C++ API changes without much notice.** Pin a version, and have CI compile
  against it. The demos were broken for months because nothing did.
- **`git add` on a folder that is itself a git clone stores only a commit pointer**,
  not the files. Without a `.gitmodules` entry, nobody else can fetch it.
