/*
 * gfx_test.cpp — pixel tests for the two gfx copies (examples/c, examples/cpp).
 *
 * The C and C++ helpers are deliberately separate implementations that must
 * behave identically (see ARCHITECTURE.md). This is what enforces it: every
 * shape is drawn by both and the resulting pixels are compared. It also pins
 * down the behaviour gfx.h promises about blending and small radii.
 *
 * Everything is drawn with SDL's software renderer into a memory surface, so no
 * window, display or GPU is involved.
 */
extern "C" {
#include "../examples/c/gfx.h"
}
#include "../examples/cpp/gfx.hpp"

#include <functional>
#include <random>
#include <vector>

static constexpr int kSize = 200;
static int g_failures = 0;

static void check(bool ok, const char *what)
{
    if (!ok) {
        SDL_LogError(SDL_LOG_CATEGORY_TEST, "FAIL: %s", what);
        ++g_failures;
    }
}

/* A renderer that draws into memory, plus helpers to look at the result. */
struct Canvas {
    SDL_Surface  *surface  = SDL_CreateSurface(kSize, kSize, SDL_PIXELFORMAT_XRGB8888);
    SDL_Renderer *renderer = SDL_CreateSoftwareRenderer(surface);

    ~Canvas()
    {
        SDL_DestroyRenderer(renderer);
        SDL_DestroySurface(surface);
    }

    /* Clear to black, run `draw`, and return the red channel of every pixel. */
    std::vector<int> red(const std::function<void(SDL_Renderer *)> &draw) const
    {
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
        SDL_RenderClear(renderer);
        draw(renderer);
        SDL_FlushRenderer(renderer);

        std::vector<int> out;
        for (int y = 0; y < kSize; ++y) {
            const auto *row = reinterpret_cast<const Uint32 *>(
                static_cast<const Uint8 *>(surface->pixels) + y * surface->pitch);
            for (int x = 0; x < kSize; ++x) {
                out.push_back(static_cast<int>((row[x] >> 16) & 0xff));
            }
        }
        return out;
    }
};

static int count_above(const std::vector<int> &pixels, int threshold)
{
    int n = 0;
    for (int p : pixels) {
        n += p > threshold;
    }
    return n;
}

/* Every shape, at random positions and sizes, must come out the same from both
 * languages. The seed is fixed so that a failure can be reproduced. */
static void test_c_and_cpp_draw_the_same_pixels(const Canvas &canvas)
{
    std::mt19937 rng(1);
    std::uniform_real_distribution<float> pos(-20.0f, kSize + 20.0f), size(0.0f, 90.0f);

    int different = 0, compared = 0;
    for (int i = 0; i < 200; ++i) {
        const float a = pos(rng), b = pos(rng), c = pos(rng), d = pos(rng),
                    e = pos(rng), f = pos(rng), s = size(rng), t = size(rng);

        const std::function<void(SDL_Renderer *)> shapes[][2] = {
            { [=](auto *r) { gfx_point(r, a, b); },         [=](auto *r) { gfx::point(r, a, b); } },
            { [=](auto *r) { gfx_line(r, a, b, c, d); },    [=](auto *r) { gfx::line(r, a, b, c, d); } },
            { [=](auto *r) { gfx_rect(r, a, b, s, t); },    [=](auto *r) { gfx::rect(r, a, b, s, t); } },
            { [=](auto *r) { gfx_fill_rect(r, a, b, s, t); }, [=](auto *r) { gfx::fill_rect(r, a, b, s, t); } },
            { [=](auto *r) { gfx_circle(r, a, b, s); },     [=](auto *r) { gfx::circle(r, a, b, s); } },
            { [=](auto *r) { gfx_fill_circle(r, a, b, s); }, [=](auto *r) { gfx::fill_circle(r, a, b, s); } },
            { [=](auto *r) { gfx_triangle(r, a, b, c, d, e, f); },
              [=](auto *r) { gfx::triangle(r, a, b, c, d, e, f); } },
            { [=](auto *r) { gfx_fill_triangle(r, a, b, c, d, e, f); },
              [=](auto *r) { gfx::fill_triangle(r, a, b, c, d, e, f); } },
        };
        for (const auto &shape : shapes) {
            const auto in_c   = canvas.red([&](auto *r) { gfx_set_color(r, 250, 120, 60, 200);  shape[0](r); });
            const auto in_cpp = canvas.red([&](auto *r) { gfx::set_color(r, 250, 120, 60, 200); shape[1](r); });
            different += in_c != in_cpp;
            ++compared;
        }
    }
    SDL_Log("C vs C++: compared %d drawings, %d differ", compared, different);
    check(different == 0, "C and C++ gfx draw identical pixels");
}

/* gfx.h tells people to switch blending on. Check both halves of that: that it
 * is needed, and that it is enough. */
static void test_alpha_needs_blending(const Canvas &canvas)
{
    const auto half_red_rect = [](SDL_Renderer *r) {
        gfx_set_color(r, 255, 0, 0, 128);
        gfx_fill_rect(r, 0, 0, kSize, kSize);
    };
    SDL_SetRenderDrawBlendMode(canvas.renderer, SDL_BLENDMODE_NONE);
    check(canvas.red(half_red_rect)[0] == 255, "without blending, alpha is ignored");

    SDL_SetRenderDrawBlendMode(canvas.renderer, SDL_BLENDMODE_BLEND);
    const int blended = canvas.red(half_red_rect)[0];
    check(blended >= 126 && blended <= 130, "with blending, alpha 128 is half strength");

    /* Not a gfx promise but the reason for the advice: if SDL ever changes this
     * default, gfx.h needs updating. */
    Canvas fresh;
    SDL_BlendMode mode = SDL_BLENDMODE_INVALID;
    SDL_GetRenderDrawBlendMode(fresh.renderer, &mode);
    check(mode == SDL_BLENDMODE_NONE, "a new renderer starts with blending off");
}

/* A pixel drawn twice with a translucent colour comes out stronger than the
 * rest, so any pixel above half strength means the outline overlapped itself. */
static void test_circle_outline_is_even(const Canvas &canvas)
{
    for (float radius : { 0.5f, 1.0f, 2.0f, 5.0f, 10.0f, 26.0f, 55.0f, 95.0f }) {
        const auto pixels = canvas.red([&](auto *r) {
            gfx_set_color(r, 255, 0, 0, 128);
            gfx_circle(r, kSize / 2.0f, kSize / 2.0f, radius);
        });
        check(count_above(pixels, 0) > 0, "circle outline draws something");
        check(count_above(pixels, 130) == 0, "circle outline draws no pixel twice");
    }
}

static void test_empty_circles_draw_nothing(const Canvas &canvas)
{
    for (float radius : { 0.0f, -5.0f }) {
        const auto pixels = canvas.red([&](auto *r) {
            gfx_set_color(r, 255, 255, 255, 255);
            gfx_circle(r, 100, 100, radius);
            gfx_fill_circle(r, 100, 100, radius);
        });
        check(count_above(pixels, 0) == 0, "radius <= 0 draws nothing");
    }
}

int main()
{
    {
        const Canvas canvas;
        if (!canvas.renderer) {
            SDL_LogError(SDL_LOG_CATEGORY_TEST, "software renderer: %s", SDL_GetError());
            return 1;
        }
        test_alpha_needs_blending(canvas);        // leaves blending on for the rest
        test_circle_outline_is_even(canvas);
        test_empty_circles_draw_nothing(canvas);
        test_c_and_cpp_draw_the_same_pixels(canvas);
    }
    SDL_Quit();
    SDL_Log("gfx_test: %s", g_failures ? "FAILED" : "ok");
    return g_failures ? 1 : 0;
}
