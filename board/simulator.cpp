#include <SDL.h>
#include <thread>
#include <iostream>
#include <atomic>
#include <cstring>
#include <chrono>
#include <mutex>
#include <utility>
#include <algorithm>
#include "VDevelopmentBoard.h"            // from Verilating "display.v"

using namespace std;

// Cross-platform quit flag and global thread handle
static std::atomic<bool> g_quit_requested{false};
static std::thread g_sim_thread;
static std::atomic<bool> g_cleanup_done{false};  // Prevent reentrant cleanup

// SDL window and surfaces (forward declaration)
static SDL_Window* g_window = nullptr;
static SDL_Surface* g_vga_surface = nullptr;

// Cleanup function called on exit or window close
void cleanup_simulation() {
    // Prevent double-join in case of concurrent calls
    if (g_cleanup_done.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    g_quit_requested.store(true, std::memory_order_release);
    if (g_sim_thread.joinable()) {
        g_sim_thread.join();
    }
    
    // Release SDL resources
    if (g_vga_surface) {
        SDL_FreeSurface(g_vga_surface);
        g_vga_surface = nullptr;
    }
    if (g_window) {
        SDL_DestroyWindow(g_window);
        g_window = nullptr;
    }
    SDL_Quit();
}

// Real-time synchronization disabled for VM/WSL performance
// Simulation runs at full speed with periodic yield()

void wait_10ns() {
    // No-op: simulation runs at full speed
}

VDevelopmentBoard* display;              // instantiation of the model

uint64_t main_time = 0;         // current simulation time
double sc_time_stamp() {        // called by $time in Verilog
    return main_time;
}

// Window dimensions (initialized in main(), may differ from requested on HiDPI)
int g_window_width = 800;
int g_window_height = 600;
const int VGA_DISPLAY_WIDTH = 640;
const int VGA_DISPLAY_HEIGHT = 480;
const int LED_AREA_HEIGHT = 80;
const int BUTTON_AREA_HEIGHT = 60;   // Minimum height for the virtual buttons
const int MARGIN_TOP = 20;      // Space for labels at top
const int MARGIN = 12;          // Margin around display areas

// SDL surfaces (declared above)
static SDL_Surface* g_screen_surface = nullptr;      // Window surface (actual display)

// Match the selected HDL raster. SDL scales either raster to the same window.
#ifdef MAZE_REALTIME_PREVIEW
constexpr int ACTIVE_WIDTH = 360;
constexpr int ACTIVE_HEIGHT = 270;
constexpr int TOTAL_WIDTH = 372;
constexpr int TOTAL_HEIGHT = 275;
constexpr int H_ACTIVE_START = 8;
constexpr int V_ACTIVE_START = 3;
#else
constexpr int ACTIVE_WIDTH = 640;
constexpr int ACTIVE_HEIGHT = 480;
constexpr int TOTAL_WIDTH = 800;
constexpr int TOTAL_HEIGHT = 525;
constexpr int H_ACTIVE_START = 144;
constexpr int V_ACTIVE_START = 35;
#endif

// The simulation publishes a complete frame at VSync. The UI copies it before
// either buffer can be reused, without touching the frame under construction.
static uint32_t buffer_a[ACTIVE_WIDTH * ACTIVE_HEIGHT] = {};
static uint32_t buffer_b[ACTIVE_WIDTH * ACTIVE_HEIGHT] = {};
static uint32_t* write_buffer = buffer_a;
static uint32_t* read_buffer = buffer_b;
static bool frame_ready = false;
static std::mutex frame_mutex;
static uint32_t RGB565_TO_SDL[65536];

void init_rgb_lookup_tables() {
    for (unsigned rgb = 0; rgb < 65536; ++rgb) {
        RGB565_TO_SDL[rgb] = SDL_MapRGB(g_vga_surface->format,
            ((rgb >> 11) & 31) * 255 / 31, ((rgb >> 5) & 63) * 255 / 63,
            (rgb & 31) * 255 / 31);
    }
}

std::atomic<bool> restart_triggered{false};

// LED state variables
std::atomic<int> leds_state[5] = {{1}, {1}, {1}, {1}, {1}}; // Initial inactive state

// Virtual button structure for mouse input
struct VirtualButton {
    SDL_Rect rect;        // Button rectangle (computed at render time)
    const char* label;    // Display label
    int key_index;        // Index in keys[] array
    bool pressed;         // Current visual/mouse state
};

static VirtualButton g_buttons[5] = {
    {{0, 0, 0, 0}, "RESET", 0, false},
    {{0, 0, 0, 0}, "B2/W",  1, false},
    {{0, 0, 0, 0}, "B3/S",  2, false},
    {{0, 0, 0, 0}, "B4/A",  3, false},
    {{0, 0, 0, 0}, "B5/D",  4, false},
};

// Track which button is currently held by mouse (-1 = none)
static int g_active_button = -1;

// VSync counter for statistics
static uint64_t g_vsync_count = 0;
static auto frame_rate_epoch = std::chrono::steady_clock::now();

// Simple 5x3 bitmap font for labels (0 = empty, 1 = pixel)
// Characters: V, G, A, L, E, D, 1, 2, 3, 4, 5, B, R, S, T
const uint8_t FONT_5x3[][5] = {
    {0b10001, 0b10001, 0b01010, 0b01010, 0b00100}, // V (0)
    {0b01110, 0b10000, 0b10111, 0b10001, 0b01110}, // G (1)
    {0b01110, 0b10001, 0b11111, 0b10001, 0b10001}, // A (2)
    {0b10000, 0b10000, 0b10000, 0b10000, 0b11111}, // L (3)
    {0b11111, 0b10000, 0b11100, 0b10000, 0b11111}, // E (4)
    {0b11110, 0b10001, 0b10001, 0b10001, 0b11110}, // D (5)
    {0b00100, 0b01100, 0b00100, 0b00100, 0b01110}, // 1 (6)
    {0b01110, 0b00001, 0b01110, 0b01000, 0b01111}, // 2 (7)
    {0b01110, 0b00001, 0b00110, 0b00001, 0b01110}, // 3 (8)
    {0b01001, 0b01001, 0b01111, 0b00001, 0b00001}, // 4 (9)
    {0b01111, 0b01000, 0b01110, 0b00001, 0b01110}, // 5 (10)
    {0b11110, 0b10001, 0b11110, 0b10001, 0b11110}, // B (11)
    {0b11110, 0b10001, 0b11110, 0b10010, 0b10001}, // R (12)
    {0b01111, 0b10000, 0b01110, 0b00001, 0b11110}, // S (13)
    {0b11111, 0b00100, 0b00100, 0b00100, 0b00100}, // T (14)
    {0b10001, 0b10001, 0b10101, 0b10101, 0b01010}, // W (15)
    {0b00001, 0b00010, 0b00100, 0b01000, 0b10000}, // / (16)
};

void draw_char(SDL_Surface* surface, int x, int y, char c, uint32_t color, int scale) {
    int idx = -1;
    switch (c) {
        case 'V': idx = 0; break;
        case 'G': idx = 1; break;
        case 'A': idx = 2; break;
        case 'L': idx = 3; break;
        case 'E': idx = 4; break;
        case 'D': idx = 5; break;
        case '1': idx = 6; break;
        case '2': idx = 7; break;
        case '3': idx = 8; break;
        case '4': idx = 9; break;
        case '5': idx = 10; break;
        case 'B': idx = 11; break;
        case 'R': idx = 12; break;
        case 'S': idx = 13; break;
        case 'T': idx = 14; break;
        case 'W': idx = 15; break;
        case '/': idx = 16; break;
    }
    if (idx < 0) return;
    
    const uint8_t* bitmap = FONT_5x3[idx];
    for (int row = 0; row < 5; row++) {
        for (int col = 0; col < 5; col++) {  // 5 columns for 5x5 font (FONT_5x3 name is misleading)
            if (bitmap[row] & (1 << (4 - col))) {
                SDL_Rect pixel = {x + col * scale, y + row * scale, scale, scale};
                SDL_FillRect(surface, &pixel, color);
            }
        }
    }
}

void draw_label(SDL_Surface* surface, int x, int y, const char* text, uint32_t color, int scale) {
    int offset = 0;
    while (*text) {
        draw_char(surface, x + offset, y, *text, color, scale);
        offset += 6 * scale;  // 5px width + 1px spacing, scaled
        text++;
    }
}

// SDL2 render function - replaces OpenGL/GLUT render
void render_sdl() {
    {
        std::lock_guard<std::mutex> lock(frame_mutex);
        if (frame_ready && SDL_LockSurface(g_vga_surface) == 0) {
            auto* dst = static_cast<uint8_t*>(g_vga_surface->pixels);
            for (int y = 0; y < ACTIVE_HEIGHT; ++y) {
                std::memcpy(dst + y * g_vga_surface->pitch,
                            read_buffer + y * ACTIVE_WIDTH,
                            ACTIVE_WIDTH * sizeof(uint32_t));
            }
            SDL_UnlockSurface(g_vga_surface);
            frame_ready = false;
        }
    }

    // 3. Clear screen background
    SDL_FillRect(g_screen_surface, NULL, 
        SDL_MapRGB(g_screen_surface->format, 25, 25, 25));
    
    // Calculate font scale based on window height (min scale = 2)
    int font_scale = g_window_height / 200;
    if (font_scale < 2) font_scale = 2;
    int font_height = 5 * font_scale;  // 5 rows * scale
    
    // 4. Calculate VGA display area (scale to fit, maintain 4:3 aspect ratio)
    // Reserve room for the LEDs and buttons below the full VGA area.
    int vga_top = MARGIN_TOP + font_height + 5;  // VGA area starts below label
    int available_height = g_window_height - vga_top - LED_AREA_HEIGHT - BUTTON_AREA_HEIGHT - 3 * MARGIN;
    int vga_display_w = g_window_width - MARGIN * 2;  // Available width (minus margins)
    int vga_display_h = vga_display_w * 3 / 4;        // Maintain 4:3 aspect ratio
    
    // If height exceeds available space, scale based on height instead
    if (vga_display_h > available_height) {
        vga_display_h = available_height;
        vga_display_w = vga_display_h * 4 / 3;
    }
    
    // Center the display
    SDL_Rect vga_rect = {
        (g_window_width - vga_display_w) / 2,
        vga_top,
        vga_display_w,
        vga_display_h
    };
    
    // 5. Scale and blit VGA area (single blit replaces 300k+ draw calls)
#if SDL_VERSION_ATLEAST(2,0,16)
    // Filter only the window enlargement. The Verilog model still supplies every source pixel.
    if (g_vga_surface->format->format != g_screen_surface->format->format ||
        SDL_SoftStretchLinear(g_vga_surface, nullptr, g_screen_surface, &vga_rect) != 0)
#endif
    SDL_BlitScaled(g_vga_surface, nullptr, g_screen_surface, &vga_rect);
    
    // Draw VGA label (in the top margin area)
    uint32_t label_color = SDL_MapRGB(g_screen_surface->format, 200, 200, 200);
    draw_label(g_screen_surface, vga_rect.x, MARGIN_TOP, "VGA", label_color, font_scale);
    
    // 6. Draw LED area (below VGA display)
    int led_y_start = vga_rect.y + vga_rect.h + MARGIN;
    SDL_Rect led_bg = {0, led_y_start, g_window_width, LED_AREA_HEIGHT};
    SDL_FillRect(g_screen_surface, &led_bg,
        SDL_MapRGB(g_screen_surface->format, 50, 50, 50));
    
    // 7. Draw 5 LEDs
    const int led_spacing = g_window_width / 6;
    const int led_radius = 15;
    for (int i = 0; i < 5; i++) {
        int cx = led_spacing * (i + 1);
        int cy = led_y_start + LED_AREA_HEIGHT / 2;
        uint32_t color = (leds_state[i].load() == 0) ?
            SDL_MapRGB(g_screen_surface->format, 255, 0, 0) :
            SDL_MapRGB(g_screen_surface->format, 50, 0, 0);
        SDL_Rect led_rect = {cx - led_radius, cy - led_radius,
                            led_radius * 2, led_radius * 2};
        SDL_FillRect(g_screen_surface, &led_rect, color);
    }
    
    // Draw LED label (centered vertically in LED area)
    int led_label_y = led_y_start + (LED_AREA_HEIGHT - font_height) / 2;
    draw_label(g_screen_surface, 10, led_label_y, "LED", label_color, font_scale);
    
    // Draw "LED1" ~ "LED5" labels below each LED
    int label_font_scale = font_scale / 3;
    if (label_font_scale < 2) label_font_scale = 2;
    int label_char_w = 6 * label_font_scale;  // 5px + 1px spacing
    int label_led_w = 4 * label_char_w;        // "LED1" width
    int label_y = led_y_start + LED_AREA_HEIGHT / 2 + led_radius + 8;
    
    for (int i = 0; i < 5; i++) {
        int cx = led_spacing * (i + 1);
        int label_x = cx - label_led_w / 2;
        draw_label(g_screen_surface, label_x, label_y, "LED", label_color, label_font_scale);
        // Draw digit (1-5) - position after "LED"
        char digit_str[2] = {static_cast<char>('1' + i), '\0'};
        draw_label(g_screen_surface, label_x + 3 * label_char_w, label_y, digit_str, label_color, label_font_scale);
    }
    
    // 8. Draw virtual button area (below LED area)
    int button_y_start = led_y_start + LED_AREA_HEIGHT + MARGIN;
    int button_area_h = g_window_height - button_y_start - MARGIN;
    if (button_area_h < BUTTON_AREA_HEIGHT) button_area_h = BUTTON_AREA_HEIGHT;
    
    // Button area background
    SDL_Rect button_bg = {0, button_y_start, g_window_width, button_area_h};
    SDL_FillRect(g_screen_surface, &button_bg,
        SDL_MapRGB(g_screen_surface->format, 40, 40, 40));
    
    // Calculate button layout: 5 square buttons, evenly spaced
    int btn_gap = 12;  // Gap between buttons
    int available_btn_width = g_window_width - MARGIN * 2;
    int btn_size = (available_btn_width - btn_gap * 4) / 5;  // Square size
    int btn_top_margin = (button_area_h - btn_size) / 2;
    if (btn_top_margin < 5) btn_top_margin = 5;
    if (btn_size > button_area_h - btn_top_margin * 2) {
        btn_size = button_area_h - btn_top_margin * 2;
    }
    
    // Text scale based on button size
    int btn_text_scale = btn_size / 28;
    if (btn_text_scale < 1) btn_text_scale = 1;
    int btn_char_w = 6 * btn_text_scale;
    
    for (int i = 0; i < 5; i++) {
        int bx = MARGIN + i * (btn_size + btn_gap);
        int by = button_y_start + btn_top_margin;
        g_buttons[i].rect = {bx, by, btn_size, btn_size};
        
        // Colors: obvious difference between pressed and unpressed
        uint32_t border_color, bg_color, text_color;
        if (g_buttons[i].pressed) {
            // Pressed: bright green background, white border, white text
            border_color = SDL_MapRGB(g_screen_surface->format, 255, 255, 255);
            bg_color     = SDL_MapRGB(g_screen_surface->format, 0, 180, 0);
            text_color   = SDL_MapRGB(g_screen_surface->format, 255, 255, 255);
        } else {
            // Unpressed: dark gray background, gray border, light gray text
            border_color = SDL_MapRGB(g_screen_surface->format, 120, 120, 120);
            bg_color     = SDL_MapRGB(g_screen_surface->format, 60, 60, 60);
            text_color   = SDL_MapRGB(g_screen_surface->format, 200, 200, 200);
        }
        
        // Draw border (outer rect)
        SDL_Rect border_rect = {bx - 2, by - 2, btn_size + 4, btn_size + 4};
        SDL_FillRect(g_screen_surface, &border_rect, border_color);
        
        // Draw background (inner rect)
        SDL_FillRect(g_screen_surface, &g_buttons[i].rect, bg_color);
        
        // Draw label centered
        int text_w = strlen(g_buttons[i].label) * btn_char_w;
        int text_x = bx + (btn_size - text_w) / 2;
        int text_y = by + (btn_size - 5 * btn_text_scale) / 2;
        draw_label(g_screen_surface, text_x, text_y, g_buttons[i].label, text_color, btn_text_scale);
    }
    
    // 9. Update window
    SDL_UpdateWindowSurface(g_window);
}

// handle up/down/left/right arrow keys
std::atomic<int> keys[5] = {{1}, {1}, {1}, {1}, {1}}; // Initialized to inactive state

// UI events can deliver mouse-down and mouse-up in one SDL poll batch.
// Present each virtual tap as a stable GPIO level long enough for HDL debounce.
static uint64_t minimum_release_ms[5] = {};
static bool release_pending[5] = {};
static uint64_t input_time_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
}
#ifdef MAZE_REALTIME_PREVIEW
// A testbench timebase only: every rule and state transition stays in HDL.
static uint64_t preview_epoch_ms = 0;
static uint32_t preview_tick_counter = 0;
#endif
static void virtual_button_down(int i) {
    minimum_release_ms[i] = input_time_ms() + 120;
    release_pending[i] = false;
    g_buttons[i].pressed = true;
    keys[i].store(0, std::memory_order_release);
}
static void virtual_button_up(int i) {
    if (i == 0) {
        keys[i].store(1, std::memory_order_release);
        g_buttons[i].pressed = false;
    } else release_pending[i] = true;
}
static void commit_virtual_releases() {
    const uint64_t now = input_time_ms();
    for (int i = 1; i < 5; ++i) {
        if (release_pending[i] && now >= minimum_release_ms[i]) {
            release_pending[i] = false;
            g_buttons[i].pressed = false;
            keys[i].store(1, std::memory_order_release);
        }
    }
}

// SDL2 event loop - replaces GLUT callback-based event handling
void run_event_loop() {
    SDL_Event e;
    bool running = true;
    
    // Strict event limit per frame
    const int MAX_EVENTS_PER_FRAME = 128;         // Keep button down/up events in the same frame
    const int TARGET_FPS = 60;
    const int FRAME_TIME_MS = 1000 / TARGET_FPS; // 16ms
    
    // Debug statistics
    uint64_t frame_count = 0;
    uint64_t total_events = 0;
    uint64_t dropped_events = 0;    // Events not processed due to limit
    uint64_t max_events_in_frame = 0;
    int64_t max_frame_time = 0;
    auto last_report = std::chrono::steady_clock::now();
    
    while (running && !g_quit_requested.load(std::memory_order_acquire)) {
        auto frame_start = std::chrono::steady_clock::now();
        frame_count++;
        
        // Count actual available events this frame (including those to be dropped)
        int available_events = 0;
        while (SDL_PollEvent(&e)) {
            available_events++;
            if (available_events <= MAX_EVENTS_PER_FRAME) {
                // Process this event
                switch (e.type) {
                    case SDL_QUIT:
                        running = false;
                        break;
                    case SDL_KEYDOWN:
                        if (!e.key.repeat) {
                            if(e.key.keysym.scancode==SDL_SCANCODE_W) virtual_button_down(1);
                            if(e.key.keysym.scancode==SDL_SCANCODE_S) virtual_button_down(2);
                            if(e.key.keysym.scancode==SDL_SCANCODE_A) virtual_button_down(3);
                            if(e.key.keysym.scancode==SDL_SCANCODE_D) virtual_button_down(4);
                        }
                        switch (e.key.keysym.sym) {
                            case SDLK_ESCAPE:
                                std::cerr << "[Input] Quit key pressed\n";
                                running = false;
                                break;
                        }
                        break;
                    case SDL_KEYUP:
                        if(e.key.keysym.scancode==SDL_SCANCODE_W) virtual_button_up(1);
                        if(e.key.keysym.scancode==SDL_SCANCODE_S) virtual_button_up(2);
                        if(e.key.keysym.scancode==SDL_SCANCODE_A) virtual_button_up(3);
                        if(e.key.keysym.scancode==SDL_SCANCODE_D) virtual_button_up(4);
                        break;
                    case SDL_WINDOWEVENT:
                        if(e.window.event==SDL_WINDOWEVENT_FOCUS_LOST) {
                            for(int i=0;i<5;++i) {
                                release_pending[i]=false;
                                g_buttons[i].pressed=false;
                                keys[i].store(1,std::memory_order_release);
                            }
                            g_active_button=-1;
                        }
                        break;
                    case SDL_MOUSEBUTTONDOWN:
                        if (e.button.button == SDL_BUTTON_LEFT) {
                            int mx = e.button.x;
                            int my = e.button.y;
                            for (int i = 0; i < 5; i++) {
                                SDL_Rect* r = &g_buttons[i].rect;
                                if (mx >= r->x && mx < r->x + r->w &&
                                    my >= r->y && my < r->y + r->h) {
                                    g_buttons[i].pressed = true;
                                    g_active_button = i;
                                    virtual_button_down(i);
                                    if (i == 0) {
                                        restart_triggered.store(true, std::memory_order_release);
                                    }
                                    std::cerr << "[Input] Button '" << g_buttons[i].label << "' pressed\n";
                                    break;
                                }
                            }
                        }
                        break;
                    case SDL_MOUSEBUTTONUP:
                        if (e.button.button == SDL_BUTTON_LEFT && g_active_button >= 0) {
                            int i = g_active_button;
                            virtual_button_up(i);
                            std::cerr << "[Input] Button '" << g_buttons[i].label << "' released\n";
                            g_active_button = -1;
                        }
                        break;
                    case SDL_MOUSEMOTION:
                        // If mouse drags out of the active button, auto-release
                        if (g_active_button >= 0) {
                            int mx = e.motion.x;
                            int my = e.motion.y;
                            SDL_Rect* r = &g_buttons[g_active_button].rect;
                            if (mx < r->x || mx >= r->x + r->w ||
                                my < r->y || my >= r->y + r->h) {
                                int i = g_active_button;
                                virtual_button_up(i);
                                std::cerr << "[Input] Button '" << g_buttons[i].label << "' released (drag out)\n";
                                g_active_button = -1;
                            }
                        }
                        break;
                }
            } else {
                // Count dropped events
                dropped_events++;
            }
        }
        
        commit_virtual_releases();
        total_events += (available_events <= MAX_EVENTS_PER_FRAME) ? available_events : MAX_EVENTS_PER_FRAME;
        if ((uint64_t)available_events > max_events_in_frame) {
            max_events_in_frame = available_events;
        }
        
        // Warning if events were dropped
        if (available_events > MAX_EVENTS_PER_FRAME) {
            std::cerr << "[EventLoop] Dropped " << (available_events - MAX_EVENTS_PER_FRAME) 
                      << " events this frame (processed " << MAX_EVENTS_PER_FRAME 
                      << "/" << available_events << ")\n";
        }
        
        // Render frame
        render_sdl();
        
        // Adaptive frame rate control
        auto frame_end = std::chrono::steady_clock::now();
        auto frame_duration = std::chrono::duration_cast<std::chrono::milliseconds>(
            frame_end - frame_start).count();
        
        if (frame_duration > max_frame_time) {
            max_frame_time = frame_duration;
        }
        
        int delay_ms = FRAME_TIME_MS - (int)frame_duration;
        if (delay_ms > 0) {
            SDL_Delay(delay_ms);
        } else if (delay_ms < -5) {
            // Frame time exceeded target by more than 5ms, output warning
            std::cerr << "[EventLoop] Slow frame: " << frame_duration 
                      << "ms (target: " << FRAME_TIME_MS << "ms)\n";
        }
        
        // Print statistics report every second
        auto now = std::chrono::steady_clock::now();
        auto elapsed = std::chrono::duration_cast<std::chrono::seconds>(now - last_report).count();
        if (elapsed >= 1) {
            std::cerr << "[EventLoop] FPS: " << frame_count 
                      << " | Events: " << total_events 
                      << " | Dropped: " << dropped_events
                      << " | MaxEvents/Frame: " << max_events_in_frame
                      << " | MaxFrameTime: " << max_frame_time << "ms\n";
            frame_count = 0;
            total_events = 0;
            dropped_events = 0;
            max_events_in_frame = 0;
            max_frame_time = 0;
            last_report = now;
        }
    }
    
    // Output final statistics
    std::cerr << "\n========== EventLoop Final Stats ==========\n";
    std::cerr << "Total frames processed: " << frame_count << "\n";
    std::cerr << "Total events processed: " << total_events << "\n";
    std::cerr << "Total events dropped:   " << dropped_events << "\n";
    std::cerr << "Max events in one frame: " << max_events_in_frame << "\n";
    std::cerr << "===========================================\n";
    
    g_quit_requested.store(true, std::memory_order_release);
}

// tracking VGA signals
int coord_x = 0;
int coord_y = 0;
bool pre_h_sync = 0;
bool pre_v_sync = 0;

// set Verilog module inputs based on arrow key inputs
void apply_input() {
    display->reset = keys[0];
    display->B2 = keys[1];
    display->B3 = keys[2];
    display->B4 = keys[3];
    display->B5 = keys[4];
#ifdef MAZE_REALTIME_PREVIEW
    display->preview_ticks = preview_tick_counter;
#endif
}

void update_leds(){
    leds_state[0].store(display->led1);
    leds_state[1].store(display->led2);
    leds_state[2].store(display->led3);
    leds_state[3].store(display->led4);
    leds_state[4].store(display->led5);
}

void display_eval(){
    apply_input();
    display->eval();
}
// simulate for a single clock
void tick(bool refresh_inputs = true) {
#ifdef MAZE_REALTIME_PREVIEW
    // Settle changes to the external timebase and pins before the pixel edge.
    ++main_time;
    display->clk = 0;
    if (refresh_inputs) apply_input();
    display->eval();
    ++main_time;
    display->clk = 1;
    display->eval();
#else
    wait_10ns();
    main_time++;
    display->clk = 1;
    display_eval();
    
    // Falling edge
    wait_10ns();
    main_time++;
    display->clk = 0;
    display_eval();
#endif
}

// globally reset the model
void reset() {
#ifdef MAZE_REALTIME_PREVIEW
    preview_epoch_ms = input_time_ms();
    preview_tick_counter = 0;
    display->preview_ticks = 0;
#endif
    // The lecture tool calls reset() on a RESET button press. Preserve its
    // held level instead of releasing keys[0] inside the model reset.
    const bool keep_pressed = (keys[0].load(std::memory_order_acquire) == 0);
    // Verilator 4 initializes ports to zero. Create a real 1->0 reset edge
    // before the divided pixel clock starts, including at initial power-on.
    display->clk = 0;
    display->reset = 1;
    display->eval();
    keys[0].store(0, std::memory_order_release);
    display->reset = 0; // Reset signal initially high (not resetting)
    display->B2 = 1;
    display->B3 = 1;
    display->B4 = 1;
    display->B5 = 1;
    display->clk = 0;
    display->eval();
    for(int i = 0; i < 10; i++) {
        tick();
    }
    if (!keep_pressed) keys[0].store(1, std::memory_order_release);
    display->reset = keys[0].load(std::memory_order_acquire);
    display->eval();
    std::cerr << "[FPGA] Model reset, held=" << keep_pressed
              << ", reset=" << int(display->reset)
              << ", rgb=" << int(display->rgb) << "\n";
    
    // Clear graphics buffers
    {
        std::lock_guard<std::mutex> lock(frame_mutex);
        std::memset(buffer_a, 0, sizeof(buffer_a));
        std::memset(buffer_b, 0, sizeof(buffer_b));
        frame_ready = true;
    }
     
    // Reset VGA signal tracking variables
    coord_x = 0;
    coord_y = 0;
    pre_h_sync = 0;
    pre_v_sync = 0;
    
    // Reset unused keys; RESET follows the actual mouse press/release.
    for (int i = 1; i < 5; i++) {
        keys[i].store(1);
    }
    
    // Reset LED states
    for (int i = 0; i < 5; i++) {
        leds_state[i].store(1);
    }
}

// read VGA outputs and update graphics buffer
void sample_pixel() {
    if (++coord_x == TOTAL_WIDTH) coord_x = 0;

    if(display->h_sync && !pre_h_sync){ // on positive edge of h_sync (active high)
        coord_x = 0;
        if (++coord_y == TOTAL_HEIGHT) coord_y = 0;
    }

    if(display->v_sync && !pre_v_sync){ // on positive edge of v_sync (active high)
        coord_y = 0;
        g_vsync_count++;
        
        if (g_vsync_count % 20 == 0) {
            const auto now = std::chrono::steady_clock::now();
            const double seconds = std::chrono::duration<double>(now - frame_rate_epoch).count();
            std::cerr << "[VGA] VSync #" << g_vsync_count
                      << " | actual scan FPS: " << 20.0 / seconds << "\n";
            frame_rate_epoch = now;
        }
    }

    if(coord_x >= H_ACTIVE_START && coord_x < H_ACTIVE_START + ACTIVE_WIDTH && 
       coord_y >= V_ACTIVE_START && coord_y < V_ACTIVE_START + ACTIVE_HEIGHT){
        int x_index = coord_x - H_ACTIVE_START;
        int y_index = coord_y - V_ACTIVE_START;
        write_buffer[y_index * ACTIVE_WIDTH + x_index] = RGB565_TO_SDL[display->rgb];
    }

    if (display->v_sync && !pre_v_sync) {
        std::lock_guard<std::mutex> lock(frame_mutex);
        std::swap(write_buffer, read_buffer);
        frame_ready = true;
    }

    pre_h_sync = display->h_sync;
    pre_v_sync = display->v_sync;
}
// simulation thread function
void simulation_loop() {
    std::cerr << "[SimThread] Starting simulation loop...\n";
    
    init_rgb_lookup_tables();
    std::this_thread::sleep_for(std::chrono::milliseconds(100));

    display = new VDevelopmentBoard;
    reset();
    
    // Statistics
    uint64_t iteration_count = 0;
    auto sim_start_time = std::chrono::steady_clock::now();

    while (!Verilated::gotFinish() && !g_quit_requested.load(std::memory_order_acquire)) {
        if (restart_triggered.exchange(false, std::memory_order_acquire)) {
            std::cerr << "[SimThread] Reset triggered\n";
            reset();
        }
        
#ifdef MAZE_REALTIME_PREVIEW
        const bool refresh_inputs = (iteration_count & 0xFF) == 0;
        if (refresh_inputs) {
            preview_tick_counter = static_cast<uint32_t>((input_time_ms()-preview_epoch_ms)/10);
        }
        tick(refresh_inputs);
#else
        tick();
        tick(); // The course clock divider advances VGA every second board clock.
#endif
        sample_pixel();
        iteration_count++;
        
        // Yield CPU periodically to prevent starving the render thread
        if ((iteration_count & 0x3FF) == 0) {
            update_leds();
            std::this_thread::yield();
        }
    }

    auto sim_end_time = std::chrono::steady_clock::now();
    auto sim_duration = std::chrono::duration_cast<std::chrono::seconds>(
        sim_end_time - sim_start_time).count();
    
    std::cerr << "\n========== Simulation Thread Stats ==========\n";
    std::cerr << "Simulation duration: " << sim_duration << "s\n";
    std::cerr << "Total iterations:    " << iteration_count << "\n";
    std::cerr << "Iterations/second:   " << (sim_duration > 0 ? iteration_count / sim_duration : 0) << "\n";
    std::cerr << "Final time stamp:    " << main_time << "\n";
    std::cerr << "=============================================\n";
    
    display->final();
    delete display;
    
    std::cerr << "[SimThread] Simulation loop ended\n";
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);   // remember args
    
    // 1. Initialize SDL (must be on main thread)
    if (SDL_Init(SDL_INIT_VIDEO) < 0) {
        std::cerr << "SDL_Init failed: " << SDL_GetError() << std::endl;
        return 1;
    }
    
    // 2. Create window (add ALLOW_HIGHDPI for macOS Retina support)
    int window_width = 800;
    int window_height = 850;
    SDL_Rect usable{};
    if (SDL_GetDisplayUsableBounds(0, &usable) == 0) {
        window_width = std::min(window_width, usable.w);
        window_height = std::min(window_height, usable.h - 40);
    }
    g_window = SDL_CreateWindow("FPGA Maze Extraction",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        window_width, window_height,
        SDL_WINDOW_SHOWN | SDL_WINDOW_ALLOW_HIGHDPI);
        
    if (!g_window) {
        std::cerr << "SDL_CreateWindow failed: " << SDL_GetError() << std::endl;
        SDL_Quit();
        return 1;
    }
    
    g_screen_surface = SDL_GetWindowSurface(g_window);
    
    // Get actual surface size (handle macOS Retina and other HiDPI screens)
    g_window_width = g_screen_surface->w;
    g_window_height = g_screen_surface->h;
    std::cout << "Window surface size: " << g_window_width << "x" << g_window_height << std::endl;
    
    // 3. Create VGA buffer surface (32-bit RGB888, cross-platform safe)
    g_vga_surface = SDL_CreateRGBSurfaceWithFormat(0, ACTIVE_WIDTH, ACTIVE_HEIGHT, 
        32, SDL_PIXELFORMAT_RGB888);
    if (!g_vga_surface) {
        std::cerr << "Failed to create VGA surface: " << SDL_GetError() << std::endl;
        SDL_DestroyWindow(g_window);
        SDL_Quit();
        return 1;
    }
    
    // 4. Start simulation thread (after SDL initialization)
    g_sim_thread = std::thread(simulation_loop);

    // 5. Run event loop (main thread)
    run_event_loop();

    // 6. Cleanup (unified path, no platform checks needed)
    cleanup_simulation();
    
    return 0;
}
