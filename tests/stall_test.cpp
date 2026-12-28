/*
 * stall_test.cpp — the 2D demos must not make objects jump after a pause.
 *
 * When the app freezes (breakpoint, laptop sleep, window drag), the clock keeps
 * going. If the next update used the whole gap as its time step, the ball would
 * cross the window in a single frame. Both demos cap the step instead.
 *
 * The real demo sources are linked in unchanged. The Makefile compiles them with
 * a few names redirected to the stand-ins below:
 *
 *     SDL_GetTicksNS   -> fake_ticks_ns, a clock we control
 *     *fill_circle     -> a spy that records where the ball is drawn
 *     main (C demo)    -> c_demo_main, so we can call it
 *
 * The C++ demo has no main() of its own; SDL_MAIN_NOIMPL stops SDL_main.h from
 * adding one, and we hand its four callbacks to SDL ourselves.
 */
#define SDL_MAIN_USE_CALLBACKS 1
#define SDL_MAIN_NOIMPL
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#undef main                     /* SDL_main.h renames it for callback apps */

#include <cmath>
#include <vector>

extern "C" int c_demo_main(int argc, char *argv[]);
static int cpp_demo_main(int argc, char *argv[])
{
    return SDL_EnterAppMainCallbacks(argc, argv, SDL_AppInit, SDL_AppIterate,
                                     SDL_AppEvent, SDL_AppQuit);
}

/* ~60 fps, except for one ten-second freeze. */
static int g_ticks_calls;
extern "C" Uint64 fake_ticks_ns(void)
{
    static constexpr Uint64 kFrame = SDL_NS_PER_SECOND / 60, kStall = 10 * SDL_NS_PER_SECOND;
    const int n = g_ticks_calls++;
    return kFrame * static_cast<Uint64>(n) + (n > 10 ? kStall : 0);
}

/* The ball is the only circle with this radius in either scene. */
static constexpr float kBallRadius = 26.0f;
static std::vector<SDL_FPoint> g_ball;

static void record(float cx, float cy, float radius)
{
    if (radius == kBallRadius) {
        g_ball.push_back(SDL_FPoint{ cx, cy });
    }
}
extern "C" void spy_fill_circle(SDL_Renderer *, float cx, float cy, float r) { record(cx, cy, r); }
namespace gfx { void spy_fill_circle(SDL_Renderer *, float cx, float cy, float r) { record(cx, cy, r); } }

static bool run(const char *name, int (*demo)(int, char **))
{
    char arg0[] = "demo", arg1[] = "--frames", arg2[] = "20";
    char *argv[] = { arg0, arg1, arg2, nullptr };

    g_ball.clear();
    g_ticks_calls = 0;
    const int exit_code = demo(3, argv);

    /* The ball moves at about 320 px/s, so a capped step is 16 px and an
     * uncapped ten-second one would be limited only by the window's edges. */
    float longest = 0.0f;
    for (size_t i = 1; i < g_ball.size(); ++i) {
        longest = std::fmax(longest, std::hypot(g_ball[i].x - g_ball[i - 1].x,
                                                g_ball[i].y - g_ball[i - 1].y));
    }
    const bool ok = exit_code == 0 && g_ball.size() == 20 && longest > 1.0f && longest < 25.0f;
    SDL_Log("%s: %d frames, longest move %.1f px: %s", name,
            static_cast<int>(g_ball.size()), longest, ok ? "ok" : "FAILED");
    return ok;
}

int main()
{
    const bool c   = run("traditional.c", c_demo_main);
    const bool cpp = run("callbacks.cpp", cpp_demo_main);
    return c && cpp ? 0 : 1;
}
