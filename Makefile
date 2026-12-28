# Makefile — primary build / run / debug driver for the SDL3 2D template.
#
# No CMake required: SDL3's compiler/linker flags are discovered via
# pkg-config (Homebrew installs sdl3.pc when you `brew install sdl3`).
#
# This template ships FIVE fully independent examples that share NO source:
#
#   examples/c/                 — C:   gfx.c + gfx.h + traditional.c (hand-written loop)
#   examples/cpp/               — C++: gfx.cpp + gfx.hpp + callbacks.cpp (SDL callbacks)
#   examples/cpp-gpu/           — C++: triangle.cpp (SDL_GPU pipeline, embedded shaders)
#   examples/cpp-gpu-shadercross/ — C++: cross-platform shaders via SDL_shadercross
#                                  (OPTIONAL — only built if SDL_shadercross is
#                                  installed; the other three keep working without it)
#   examples/cpp-bgfx/          — C++: hello_bgfx.cpp + triangle_bgfx.cpp + .sc shaders.
#                                  Same problem as cpp-gpu/ solved with the bgfx
#                                  library instead of SDL_GPU. (OPTIONAL — macOS only,
#                                  and built only when a recent enough bgfx is at
#                                  BGFX_PREFIX. See cpp-bgfx/README.md.)
#
# Each demo is built ONLY from its own folder; the object trees live in
# separate build subdirectories and never cross. Copy any folder out and it
# stands alone.
#
# Targets:
#   make                    build all available demos into build/   (release, -O2)
#   make run-c              build + run the C / traditional-loop demo
#   make run-cpp            build + run the C++ / callbacks demo
#   make run-gpu            build + run the C++ / SDL_GPU triangle demo
#   make run-shadercross    build + run the C++ / SDL_shadercross demo (needs shadercross)
#   make run-bgfx           build + run the C++ / bgfx hello demo (needs bgfx)
#   make run-bgfx-triangle  build + run the C++ / bgfx hello-triangle demo
#   make test               run the automated checks in tests/ (no window or GPU needed)
#   make smoke              build all, run each with --frames 120 (non-interactive;
#                           needs a display and a GPU driver)
#   make shaders            compile the shadercross demo's GLSL sources to SPIR-V via
#                           glslangValidator (no DXC needed). run-shadercross and smoke
#                           already do this when the .spv files are missing or older
#                           than the .glsl ones. Writes into
#                           examples/cpp-gpu-shadercross/shaders/build/
#   make shaders-hlsl       same idea but from the HLSL sources via the `shadercross`
#                           CLI (needs DXC). Also emits MSL/DXIL side-outputs for
#                           inspection.
#   make bgfx-shaders       compile the .sc bgfx shader sources to Metal bytecode
#                           via bgfx's `shaderc` (built as part of bgfx.cmake).
#                           Writes into examples/cpp-bgfx/shaders/build/metal/.
#   make gpu-spirv          regenerate examples/cpp-gpu/triangle_spirv.h after editing
#                           examples/cpp-gpu/shaders/*.glsl (needs glslangValidator)
#   make debug-c            build the C demo with -g -O0, launch lldb
#   make debug-cpp          build the C++ demo with -g -O0, launch lldb
#   make debug-gpu          build the GPU demo with -g -O0, launch lldb
#   make debug-shadercross  build the shadercross demo with -g -O0, launch lldb
#   make debug-bgfx         build the bgfx hello demo with -g -O0, launch lldb
#   make debug-bgfx-triangle build the bgfx triangle demo with -g -O0, launch lldb
#   make compdb             (re)generate compile_commands.json for editors (clangd)
#   make clean              remove everything this Makefile built
#
#   make DEBUG=1 <target>   use -g -O0 instead of -O2. Debug builds go to build/debug/,
#                           so they never get mixed up with the release ones in build/.

# If a recipe fails halfway, delete its output, so a truncated shader or binary
# is never mistaken for an up-to-date one on the next run.
.DELETE_ON_ERROR:

# Default to clang/clang++, but still honour an env var or `make CC=...`
# override. `?=` alone won't work here: Make predefines CC=cc / CXX=c++ as
# built-ins, so we only override when the value is that built-in default.
ifeq ($(origin CC),default)
CC := clang
endif
ifeq ($(origin CXX),default)
CXX := clang++
endif

# SDL3 flags from pkg-config (needs `brew install sdl3`).
SDL_CFLAGS := $(shell pkg-config --cflags sdl3 2>/dev/null)
SDL_LIBS   := $(shell pkg-config --libs   sdl3 2>/dev/null)

# Optional: SDL_shadercross. The build doesn't fail without it — the
# demo_gpu_shadercross target is just skipped with a friendly message.
# Upstream's pkg-config file is `sdl3-shadercross`; some package managers
# install it as `SDL3_shadercross`, so we probe both.
SHADERCROSS_PC := $(shell pkg-config --exists sdl3-shadercross 2>/dev/null && echo sdl3-shadercross || (pkg-config --exists SDL3_shadercross 2>/dev/null && echo SDL3_shadercross))
ifneq ($(SHADERCROSS_PC),)
SHADERCROSS_OK     := yes
SHADERCROSS_CFLAGS := $(shell pkg-config --cflags $(SHADERCROSS_PC))
SHADERCROSS_LIBS   := $(shell pkg-config --libs   $(SHADERCROSS_PC))
# Bake an rpath for shadercross's libdir into the binary at link time. macOS's
# System Integrity Protection strips DYLD_* env vars when binaries are spawned
# under /bin/sh (which `make` uses), so DYLD_LIBRARY_PATH=… isn't a reliable
# fallback — a static rpath is what actually keeps `make run-shadercross` and
# `make smoke` working when shadercross was installed to a non-default prefix
# (e.g. /usr/local/lib on Apple Silicon where SDL3 lives under /opt/homebrew).
SHADERCROSS_LIBDIR := $(shell pkg-config --variable=libdir $(SHADERCROSS_PC) 2>/dev/null)
ifneq ($(SHADERCROSS_LIBDIR),)
SHADERCROSS_LIBS += -Wl,-rpath,$(SHADERCROSS_LIBDIR)
endif
endif
SHADERCROSS_BIN := $(shell command -v shadercross 2>/dev/null)
# glslangValidator (`brew install glslang`) compiles GLSL → SPIR-V without
# needing DirectXShaderCompiler. It is the preferred backend for `make shaders`
# because (a) it is in Homebrew, and (b) shadercross's HLSL-input path requires
# DXC, which isn't bundled on macOS. shadercross's CLI is still used for
# `make shaders-hlsl` (the HLSL-source workflow), which needs DXC.
GLSLANG_BIN := $(shell command -v glslangValidator 2>/dev/null)

# Optional: bgfx (https://github.com/bkaradzic/bgfx). Like shadercross, it is
# an exception to the "just install SDL3" rule: it is built from source by the
# user via the bgfx.cmake wrapper repo (see examples/cpp-bgfx/README.md).
# BGFX_PREFIX is where `cmake --install` put it.
#
# bgfx changes its C++ API often, so finding the headers is not enough. The
# examples use the SwapChain-based init, and an older install would fail with a
# page of confusing compiler errors. BGFX_API_VERSION tells the two apart.
BGFX_PREFIX  ?= third_party/bgfx-install/install
BGFX_TAG     := v1.178.9699-627
BGFX_MIN_API := 178
BGFX_API     := $(shell sed -n 's/.*BGFX_API_VERSION UINT32_C(\([0-9]*\)).*/\1/p' $(BGFX_PREFIX)/include/bgfx/defines.h 2>/dev/null)
UNAME_S      := $(shell uname -s)

# BGFX_SKIP is the reason the bgfx demos cannot be built here; empty means they can.
BGFX_SKIP :=
ifneq ($(UNAME_S),Darwin)
BGFX_SKIP := the bgfx demos are macOS-only
else ifeq ($(BGFX_API),)
BGFX_SKIP := bgfx not found at BGFX_PREFIX=$(BGFX_PREFIX)
else ifneq ($(shell [ $(BGFX_API) -ge $(BGFX_MIN_API) ] && echo ok),ok)
BGFX_SKIP := bgfx at $(BGFX_PREFIX) is too old (API $(BGFX_API), need $(BGFX_MIN_API)+; use $(BGFX_TAG))
endif

BGFX_SHADERC    := $(BGFX_PREFIX)/bin/shaderc
# bgfx_shader.sh, which every .sc file includes, is installed with the headers.
BGFX_SHADER_INC := $(BGFX_PREFIX)/include/bgfx

# Release by default; `make DEBUG=1` or the debug-* targets switch to -g -O0.
# make does not notice changed compiler flags, so the two kinds of build live in
# different directories: sharing one would silently hand you whichever was
# built first. (CMake stays out of the way too: it puts its binaries in bin/.)
DEBUG_BUILD := build/debug
ifdef DEBUG
OPT   := -g -O0
BUILD := $(DEBUG_BUILD)
else
OPT   := -O2
BUILD := build
endif

WARN := -Wall -Wextra

# Each example only ever sees its own directory on the include path, so there
# is no way for one to accidentally pick up the other's header.
C_DIR    := examples/c
CPP_DIR  := examples/cpp
GPU_DIR  := examples/cpp-gpu
SC_DIR   := examples/cpp-gpu-shadercross
BGFX_DIR := examples/cpp-bgfx

CFLAGS       := -std=c11   $(WARN) $(OPT) -I$(C_DIR)   $(SDL_CFLAGS)
CXXFLAGS     := -std=c++17 $(WARN) $(OPT) -I$(CPP_DIR) $(SDL_CFLAGS)
# The GPU demo gets its OWN private include path so the cpp-gpu folder can
# never see the cpp folder (independence rule — same as the C/C++ split).
GPU_CXXFLAGS := -std=c++17 $(WARN) $(OPT) -I$(GPU_DIR) $(SDL_CFLAGS)
# Same rule for the shadercross demo, plus shadercross's own cflags. SHADER_DIR
# tells the program where `make shaders` puts its output. It is an absolute path
# so the demo can be started from any directory.
SC_CXXFLAGS  := -std=c++17 $(WARN) $(OPT) -I$(SC_DIR)  $(SDL_CFLAGS) $(SHADERCROSS_CFLAGS) \
                -DSHADER_DIR='"$(CURDIR)/$(SC_DIR)/shaders/build"'
LDLIBS       := $(SDL_LIBS)

# bgfx demo flags. -I$(BGFX_DIR) keeps the per-folder isolation rule, then bgfx's
# own headers. bgfx itself is written in C++20, so these demos match it.
BGFX_CXXFLAGS := -std=c++20 $(WARN) $(OPT) -I$(BGFX_DIR) -I$(BGFX_PREFIX)/include $(SDL_CFLAGS) \
                 -DSHADER_DIR='"$(CURDIR)/$(BGFX_DIR)/shaders/build"' \
                 -DBX_CONFIG_DEBUG=0   # bx's headers insist on this being defined
# bgfx is a static library, so the Apple frameworks it uses have to be named
# here (Metal rendering, plus its hardware video decoder). The list mirrors
# bgfx.cmake's cmake/bgfx/bgfx.cmake; CMake users get it automatically.
BGFX_LIBS := -L$(BGFX_PREFIX)/lib -lbgfx -lbimg -lbx \
             -framework Cocoa -framework Metal -framework QuartzCore \
             -framework IOKit -framework CoreFoundation \
             -framework VideoToolbox -framework CoreMedia -framework CoreVideo

C_BIN    := $(BUILD)/demo_traditional
CPP_BIN  := $(BUILD)/demo_callbacks
GPU_BIN  := $(BUILD)/demo_gpu
SC_BIN   := $(BUILD)/demo_gpu_shadercross
BGFX_BIN := $(BUILD)/demo_bgfx
BGFX_TRI_BIN := $(BUILD)/demo_bgfx_triangle

# bgfx shader output directory — populated by `make bgfx-shaders` from the
# .sc sources. Renderer-specific subdir (Metal-only on macOS); see the
# README in $(BGFX_DIR)/ for re-compiling to other backends.
BGFX_SHADER_OUT  := $(BGFX_DIR)/shaders/build/metal
BGFX_SHADER_BINS := $(BGFX_SHADER_OUT)/vs_triangle.bin $(BGFX_SHADER_OUT)/fs_triangle.bin

# Where `make shaders` writes its cross-compiled output.
SC_SHADER_DIR := $(SC_DIR)/shaders
SC_SHADER_OUT := $(SC_SHADER_DIR)/build
SC_SPV        := $(SC_SHADER_OUT)/triangle.vert.spv $(SC_SHADER_OUT)/triangle.frag.spv

.PHONY: all run-c run-cpp run-gpu run-shadercross run-bgfx run-bgfx-triangle \
        test smoke shaders shaders-hlsl bgfx-shaders gpu-spirv \
        debug-c debug-cpp debug-gpu debug-shadercross debug-bgfx debug-bgfx-triangle \
        compdb clean \
        check-sdl check-shadercross check-shadercross-bin check-glslang check-bgfx

# `all` is gated on which optional dependencies are present: the three core
# demos always build (just install SDL3); the shadercross and bgfx demos each
# join in when their toolchain is detected. The optional blocks are independent
# — neither blocks the other, and either can be absent without affecting the
# rest. The bgfx triangle also needs shaderc, which bgfx can be built without.
CORE_BINS := $(C_BIN) $(CPP_BIN) $(GPU_BIN)
OPT_BINS  :=
ifeq ($(SHADERCROSS_OK),yes)
    OPT_BINS += $(SC_BIN)
endif
ifeq ($(BGFX_SKIP),)
    OPT_BINS += $(BGFX_BIN)
ifneq ($(wildcard $(BGFX_SHADERC)),)
    OPT_BINS += $(BGFX_TRI_BIN)
endif
endif

all: check-sdl $(CORE_BINS) $(OPT_BINS)
ifneq ($(SHADERCROSS_OK),yes)
	@echo
	@echo "NOTE: SDL_shadercross not found via pkg-config — skipping demo_gpu_shadercross."
	@echo "      See $(SC_DIR)/README.md to build SDL_shadercross from source."
endif
ifneq ($(BGFX_SKIP),)
	@echo
	@echo "NOTE: $(BGFX_SKIP) — skipping demo_bgfx / demo_bgfx_triangle."
	@echo "      See $(BGFX_DIR)/README.md for how to install bgfx."
else ifeq ($(wildcard $(BGFX_SHADERC)),)
	@echo
	@echo "NOTE: $(BGFX_SHADERC) not found — skipping demo_bgfx_triangle."
	@echo "      See $(BGFX_DIR)/README.md for how to build bgfx with its shader tools."
endif

# Fail early with a clear message if SDL3 isn't installed yet.
check-sdl:
	@pkg-config --exists sdl3 || { \
		echo "ERROR: SDL3 not found by pkg-config."; \
		echo "Install it first:  brew install sdl3   (Linux: your distribution's SDL3 development package)"; \
		exit 1; }

# Same idea for SDL_shadercross — but only fires when you explicitly target
# `make run-shadercross` / `make debug-shadercross` / `make shaders`, never
# during the default `make` (which gracefully skips it instead).
check-shadercross: check-sdl
	@[ "$(SHADERCROSS_OK)" = "yes" ] || { \
		echo "ERROR: SDL_shadercross not found by pkg-config."; \
		echo "See $(SC_DIR)/README.md for build instructions on macOS."; \
		exit 1; }

# `make shaders` / `make gpu-spirv` need glslangValidator (Homebrew: brew install
# glslang; Debian/Ubuntu: glslang-tools).
check-glslang:
	@[ -n "$(GLSLANG_BIN)" ] || { \
		echo "ERROR: glslangValidator not on PATH."; \
		echo "Install it first:  brew install glslang   (Debian/Ubuntu: glslang-tools)"; \
		exit 1; }

# `make shaders-hlsl` needs the shadercross CLI built with DXC support.
# (The CLI may exist independently of the library .pc file in unusual installs,
# so it gets its own check separate from check-shadercross.)
check-shadercross-bin:
	@[ -n "$(SHADERCROSS_BIN)" ] || { \
		echo "ERROR: shadercross CLI not on PATH."; \
		echo "Build it from source — see $(SC_DIR)/README.md."; \
		exit 1; }

# bgfx availability — fires only for explicit bgfx targets, so the default
# `make` still skips them gracefully when bgfx is absent.
check-bgfx: check-sdl
	@[ -z "$(BGFX_SKIP)" ] || { \
		echo "ERROR: $(BGFX_SKIP)."; \
		echo "See $(BGFX_DIR)/README.md for how to install bgfx."; \
		exit 1; }

# Separate object subdirectories keep each example's artifacts disjoint.
$(BUILD)/c $(BUILD)/cpp $(BUILD)/cpp-gpu $(BUILD)/cpp-gpu-shadercross $(BUILD)/cpp-bgfx:
	mkdir -p $@

# --- C example: its own gfx.o, compiled and linked with the C compiler. ---
$(BUILD)/c/gfx.o: $(C_DIR)/gfx.c $(C_DIR)/gfx.h | $(BUILD)/c
	$(CC) $(CFLAGS) -c $< -o $@

$(C_BIN): $(C_DIR)/traditional.c $(BUILD)/c/gfx.o | $(BUILD)/c
	$(CC) $(CFLAGS) $^ -o $@ $(LDLIBS)

# --- C++ example: its own gfx.o, compiled and linked with the C++ compiler.
#     Nothing here is shared with the C target above. ---
$(BUILD)/cpp/gfx.o: $(CPP_DIR)/gfx.cpp $(CPP_DIR)/gfx.hpp | $(BUILD)/cpp
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(CPP_BIN): $(CPP_DIR)/callbacks.cpp $(BUILD)/cpp/gfx.o | $(BUILD)/cpp
	$(CXX) $(CXXFLAGS) $^ -o $@ $(LDLIBS)

# --- C++ SDL_GPU example: a single self-contained translation unit (shaders
#     are embedded, so there is no gfx and no second .o). Built
#     only from examples/cpp-gpu/, with that folder as its sole include path. ---
$(GPU_BIN): $(GPU_DIR)/triangle.cpp $(GPU_DIR)/triangle_spirv.h | $(BUILD)/cpp-gpu
	$(CXX) $(GPU_CXXFLAGS) $< -o $@ $(LDLIBS)

# --- C++ SDL_GPU + SDL_shadercross example: same shape as the GPU demo, plus
#     SDL_shadercross linkage. Only built when shadercross was detected (the
#     `ifeq` around `all` keeps this target out of the default build otherwise),
#     but the rule below is always defined so `make $(SC_BIN)` gives a real
#     error if you try to build it directly without shadercross. ---
$(SC_BIN): $(SC_DIR)/triangle_shadercross.cpp | $(BUILD)/cpp-gpu-shadercross
	$(CXX) $(SC_CXXFLAGS) $< -o $@ $(LDLIBS) $(SHADERCROSS_LIBS)

# --- C++ bgfx hello demo: SDL3-window + bgfx clear + debug-text overlay, no
#     shaders. Single self-contained translation unit (no gfx, no shadercross),
#     compiled only from $(BGFX_DIR) with its own private include path. Only
#     built when BGFX_SKIP is empty (gated by `all`); the rule itself is always
#     defined so a direct `make $(BGFX_BIN)` errors clearly if bgfx is missing,
#     same as $(SC_BIN). ---
$(BGFX_BIN): $(BGFX_DIR)/hello_bgfx.cpp | $(BUILD)/cpp-bgfx
	$(CXX) $(BGFX_CXXFLAGS) $< -o $@ $(LDLIBS) $(BGFX_LIBS)

# --- C++ bgfx triangle demo: full hello-triangle. The compiled shaders are
#     prerequisites, so building or running the demo compiles them first when
#     they are missing or older than their .sc source. ---
$(BGFX_TRI_BIN): $(BGFX_DIR)/triangle_bgfx.cpp $(BGFX_SHADER_BINS) | $(BUILD)/cpp-bgfx
	$(CXX) $(BGFX_CXXFLAGS) $< -o $@ $(LDLIBS) $(BGFX_LIBS)

# Compile the .sc shader sources into per-renderer .bin bytecode. The demos are
# macOS-only, so we target Metal only; the README explains how to re-run shaderc
# with `-p spirv` / `-p s_5_0` / etc. for other backends.
#
# The tool check sits inside the recipe, not in a prerequisite: a phony
# prerequisite runs every time, so it would demand shaderc even when the
# compiled shaders are already there.
$(BGFX_SHADER_OUT)/vs_triangle.bin: SHADER_STAGE := vertex
$(BGFX_SHADER_OUT)/fs_triangle.bin: SHADER_STAGE := fragment
$(BGFX_SHADER_BINS): $(BGFX_SHADER_OUT)/%.bin: $(BGFX_DIR)/shaders/%.sc $(BGFX_DIR)/shaders/varying.def.sc
	@[ -x "$(BGFX_SHADERC)" ] || { \
		echo "ERROR: bgfx's shader compiler not found at $(BGFX_SHADERC)."; \
		echo "       Rebuild bgfx with -DBGFX_BUILD_TOOLS=ON — see $(BGFX_DIR)/README.md."; \
		exit 1; }
	@mkdir -p $(@D)
	$(BGFX_SHADERC) -f $< \
	    --varyingdef $(BGFX_DIR)/shaders/varying.def.sc \
	    -i $(BGFX_SHADER_INC) \
	    --platform osx -p metal --type $(SHADER_STAGE) \
	    -o $@

bgfx-shaders: $(BGFX_SHADER_BINS)
	@echo
	@echo "bgfx Metal bytecode in $(BGFX_SHADER_OUT)/:"
	@ls -1 $(BGFX_SHADER_OUT)/*.bin | sed 's/^/  /'

run-c: check-sdl $(C_BIN)
	./$(C_BIN)

run-cpp: check-sdl $(CPP_BIN)
	./$(CPP_BIN)

run-gpu: check-sdl $(GPU_BIN)
	./$(GPU_BIN)

run-shadercross: check-shadercross $(SC_SPV) $(SC_BIN)
	./$(SC_BIN)

run-bgfx: check-bgfx $(BGFX_BIN)
	./$(BGFX_BIN)

run-bgfx-triangle: check-bgfx $(BGFX_TRI_BIN)
	./$(BGFX_TRI_BIN)

# --- Automated checks (tests/). Unlike the examples these do look across
#     folders: comparing the C and C++ gfx copies is part of the point. They run
#     on SDL's "dummy" video driver, so they need neither a display nor a GPU. ---
TEST_DIR      := tests
TEST_OUT      := $(BUILD)/tests
TEST_CXXFLAGS := -std=c++17 $(WARN) $(OPT) $(SDL_CFLAGS)

$(TEST_OUT):
	mkdir -p $@

$(TEST_OUT)/gfx_test: $(TEST_DIR)/gfx_test.cpp $(BUILD)/c/gfx.o $(BUILD)/cpp/gfx.o | $(TEST_OUT)
	$(CXX) $(TEST_CXXFLAGS) $^ -o $@ $(LDLIBS)

# The demo sources, unmodified, with a few names redirected to stand-ins. See
# the comment at the top of stall_test.cpp.
$(TEST_OUT)/stall_c.o: $(C_DIR)/traditional.c $(C_DIR)/gfx.h | $(TEST_OUT)
	$(CC) $(CFLAGS) -Dmain=c_demo_main -DSDL_GetTicksNS=fake_ticks_ns \
	    -Dgfx_fill_circle=spy_fill_circle -c $< -o $@

$(TEST_OUT)/stall_cpp.o: $(CPP_DIR)/callbacks.cpp $(CPP_DIR)/gfx.hpp | $(TEST_OUT)
	$(CXX) $(CXXFLAGS) -DSDL_MAIN_NOIMPL -DSDL_GetTicksNS=fake_ticks_ns \
	    -Dfill_circle=spy_fill_circle -c $< -o $@

$(TEST_OUT)/stall_test: $(TEST_DIR)/stall_test.cpp $(TEST_OUT)/stall_c.o $(TEST_OUT)/stall_cpp.o \
                        $(BUILD)/c/gfx.o $(BUILD)/cpp/gfx.o | $(TEST_OUT)
	$(CXX) $(TEST_CXXFLAGS) $^ -o $@ $(LDLIBS)

test: check-sdl $(CORE_BINS) $(OPT_BINS) $(TEST_OUT)/gfx_test $(TEST_OUT)/stall_test
	SDL_VIDEO_DRIVER=dummy ./$(TEST_OUT)/gfx_test
	SDL_VIDEO_DRIVER=dummy ./$(TEST_OUT)/stall_test
	./$(TEST_DIR)/cli_test.sh $(addprefix ./,$(CORE_BINS) $(OPT_BINS))
	./$(TEST_DIR)/hlsl_sync_test.sh

# Non-interactive: render 120 frames each and exit. Used to verify the build
# without a human closing windows. This opens real windows, so it needs a
# display and a GPU driver; `make test` is the variant that needs neither.
#
# Optional demos run only if they were built (see `all`). The shadercross one
# also needs its .spv files, so it is skipped if those neither exist nor can be
# compiled here.
ifeq ($(SHADERCROSS_OK),yes)
ifneq ($(GLSLANG_BIN)$(word 2,$(wildcard $(SC_SPV))),)
SMOKE_SC := yes
endif
endif

smoke: all $(if $(SMOKE_SC),$(SC_SPV))
	./$(C_BIN)   --frames 120
	./$(CPP_BIN) --frames 120
	./$(GPU_BIN) --frames 120
ifeq ($(SMOKE_SC),yes)
	./$(SC_BIN)  --frames 120
else ifeq ($(SHADERCROSS_OK),yes)
	@echo "NOTE: skipping demo_gpu_shadercross in smoke — no compiled shaders and no glslangValidator."
endif
ifneq ($(filter $(BGFX_BIN),$(OPT_BINS)),)
	./$(BGFX_BIN) --frames 120
endif
ifneq ($(filter $(BGFX_TRI_BIN),$(OPT_BINS)),)
	./$(BGFX_TRI_BIN) --frames 120
endif

# Offline-CLI workflow — DEFAULT (no DXC needed).
#
# Compiles the GLSL sources in shaders/*.glsl to SPIR-V using glslangValidator
# (Homebrew: brew install glslang). The .spv outputs are what
# `./demo_gpu_shadercross --mode spirv` (the default mode) loads at runtime;
# shadercross then transpiles each one into the device's native format
# (MSL/SPIRV/DXIL) — that transpile path is the part that does NOT need DXC.
#
# Authoring in HLSL instead? `make shaders-hlsl` below uses the shadercross
# CLI on the .hlsl sources; that path DOES need DXC linked into shadercross,
# which on macOS is a separate install — see $(SC_DIR)/README.md.
$(SC_SPV): $(SC_SHADER_OUT)/%.spv: $(SC_SHADER_DIR)/%.glsl
	@[ -n "$(GLSLANG_BIN)" ] || { \
		echo "ERROR: $@ is missing or out of date, and glslangValidator is not on PATH."; \
		echo "Install it first:  brew install glslang   (Debian/Ubuntu: glslang-tools)"; \
		exit 1; }
	@mkdir -p $(@D)
	$(GLSLANG_BIN) -V $< -o $@

# Asking for it by name always recompiles from GLSL, because `make shaders-hlsl`
# writes to the same .spv files and would otherwise look up to date here.
shaders: check-glslang
	@rm -f $(SC_SPV)
	@$(MAKE) --no-print-directory $(SC_SPV)
	@echo
	@echo "Cross-compiled SPIR-V in $(SC_SHADER_OUT)/ (from GLSL via glslangValidator)."
	@echo "Now run:  make run-shadercross"

# Regenerate the SPIR-V that examples/cpp-gpu/triangle.cpp embeds for Vulkan.
# The header is committed, so this is only needed after editing the .glsl files.
# -g0 leaves out debug names, which roughly halves the size.
gpu-spirv: check-glslang | $(BUILD)/cpp-gpu
	$(GLSLANG_BIN) -V -g0 --vn kVertexShaderSPIRV   $(GPU_DIR)/shaders/triangle.vert.glsl -o $(BUILD)/cpp-gpu/vert.inc
	$(GLSLANG_BIN) -V -g0 --vn kFragmentShaderSPIRV $(GPU_DIR)/shaders/triangle.frag.glsl -o $(BUILD)/cpp-gpu/frag.inc
	@{ echo '// triangle_spirv.h — GENERATED by "make gpu-spirv" from shaders/*.glsl. Do not edit.'; \
	   echo '//'; \
	   echo '// The two shaders of triangle.cpp as SPIR-V, the binary format Vulkan reads.'; \
	   echo '#pragma once'; echo; echo '#include <cstdint>'; echo; \
	   sed -e '/#pragma once/d' -e '/^[[:space:]]*\/\//d' $(BUILD)/cpp-gpu/vert.inc $(BUILD)/cpp-gpu/frag.inc; \
	 } > $(GPU_DIR)/triangle_spirv.h
	@echo "Wrote $(GPU_DIR)/triangle_spirv.h"

# Offline-CLI workflow — HLSL variant (REQUIRES shadercross built with DXC).
#
# Same idea as `make shaders`, but starts from the .hlsl sources and exercises
# the shadercross CLI's HLSL pipeline. Produces SPIR-V plus the inspectable
# MSL / DXIL side-outputs that show what each backend natively consumes. Most
# users won't need this — the default `make shaders` is sufficient to run
# `--mode spirv`. Use this when you want to verify the HLSL workflow itself,
# or to see the per-backend bytecode side by side. MSL and DXIL lines are
# prefixed with `-` so the recipe degrades gracefully if a particular target
# isn't built into the local shadercross.
shaders-hlsl: check-shadercross-bin
	@mkdir -p $(SC_SHADER_OUT)
	$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.vert.hlsl -s HLSL -d SPIRV -t vertex   -o $(SC_SHADER_OUT)/triangle.vert.spv
	$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.frag.hlsl -s HLSL -d SPIRV -t fragment -o $(SC_SHADER_OUT)/triangle.frag.spv
	-$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.vert.hlsl -s HLSL -d MSL   -t vertex   -o $(SC_SHADER_OUT)/triangle.vert.msl
	-$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.frag.hlsl -s HLSL -d MSL   -t fragment -o $(SC_SHADER_OUT)/triangle.frag.msl
	-$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.vert.hlsl -s HLSL -d DXIL  -t vertex   -o $(SC_SHADER_OUT)/triangle.vert.dxil
	-$(SHADERCROSS_BIN) $(SC_SHADER_DIR)/triangle.frag.hlsl -s HLSL -d DXIL  -t fragment -o $(SC_SHADER_OUT)/triangle.frag.dxil
	@echo
	@echo "Cross-compiled shaders in $(SC_SHADER_OUT)/ (from HLSL via shadercross):"
	@ls -1 $(SC_SHADER_OUT)/ | sed 's/^/  /'

# Build with -g -O0 into build/debug/, then drop into lldb. The nested make is
# what switches the flags and the output directory (see DEBUG above).
debug-c: check-sdl
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_traditional
	lldb ./$(DEBUG_BUILD)/demo_traditional

debug-cpp: check-sdl
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_callbacks
	lldb ./$(DEBUG_BUILD)/demo_callbacks

debug-gpu: check-sdl
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_gpu
	lldb ./$(DEBUG_BUILD)/demo_gpu

debug-shadercross: check-shadercross $(SC_SPV)
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_gpu_shadercross
	lldb ./$(DEBUG_BUILD)/demo_gpu_shadercross

debug-bgfx: check-bgfx
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_bgfx
	lldb ./$(DEBUG_BUILD)/demo_bgfx

debug-bgfx-triangle: check-bgfx
	$(MAKE) DEBUG=1 $(DEBUG_BUILD)/demo_bgfx_triangle
	lldb ./$(DEBUG_BUILD)/demo_bgfx_triangle

# Editor IntelliSense (clangd / VS Code C/C++) needs a compilation database
# to know SDL3's include path and the per-file flags. CMake emits one when
# configured; we keep that configure step in a dedicated subdir, then symlink
# the result to the repo root where clangd auto-discovers it.
compdb: check-sdl
	cmake -S . -B build/cmake >/dev/null
	ln -sf build/cmake/compile_commands.json compile_commands.json
	@echo "compile_commands.json ready - reload VS Code (or run: clangd: Restart language server)."

# Only what this Makefile built. A CMake tree inside build/ is left alone.
clean:
	rm -rf build/debug build/c build/cpp build/cpp-gpu build/cpp-gpu-shadercross build/cpp-bgfx build/tests
	rm -f build/demo_*
