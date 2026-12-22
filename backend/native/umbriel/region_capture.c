#define _GNU_SOURCE
#include <fcntl.h>
#include <png.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sysexits.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wayland-client.h>
#include "capture-client.h"

typedef struct umbriel_screen_capture_manager_v1 Manager;

struct Capture {
    Manager *manager;
    uint32_t width, height, action;
    bool done, cancelled, invalid;
    void *pixels;
};

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    struct Capture *capture = data;
    const struct wl_interface *type = &umbriel_screen_capture_manager_v1_interface;
    if (!capture->manager && version >= 1 && !strcmp(interface, type->name))
        capture->manager = wl_registry_bind(registry, name, type, version >= 2 ? 2 : 1);
}

static void removed(void *data, struct wl_registry *registry, uint32_t name) {}

static void frame(void *data, Manager *manager, uint32_t serial, const char *output, uint32_t width, uint32_t height) {
    struct Capture *capture = data;
    if (serial != 1 || capture->width || !width || !height || (uint64_t)width * height > 67108864) {
        capture->invalid = true;
        return;
    }
    capture->width = width;
    capture->height = height;
}

static void cursor(void *data, Manager *manager, uint32_t serial, int32_t fd,
                   int32_t left, int32_t top, uint32_t width, uint32_t height) {
    close(fd);
}

static void ready(void *data, Manager *manager, uint32_t serial, int32_t fd, uint32_t action) {
    struct Capture *capture = data;
    const size_t bytes = (size_t)capture->width * capture->height * 4;
    struct stat info;
    const int seals = fcntl(fd, F_GET_SEALS);
    const int required = F_SEAL_WRITE | F_SEAL_SHRINK | F_SEAL_GROW;
    if (!capture->invalid && serial == 1 && bytes && action <= UMBRIEL_SCREEN_CAPTURE_MANAGER_V1_ACTION_SAVE
            && seals >= 0 && (seals & required) == required && fstat(fd, &info) == 0 && info.st_size == (off_t)bytes) {
        capture->pixels = mmap(NULL, bytes, PROT_READ, MAP_PRIVATE, fd, 0);
        capture->action = action;
    }
    close(fd);
    umbriel_screen_capture_manager_v1_release(manager);
    capture->done = true;
}

static void failed(void *data, Manager *manager, uint32_t serial) {
    struct Capture *capture = data;
    capture->done = true;
}

static void cancelled(void *data, Manager *manager, uint32_t serial) {
    struct Capture *capture = data;
    capture->cancelled = serial == 1;
    capture->done = true;
}

static void color(void *data, Manager *manager, uint32_t serial, uint32_t rgb) {
    failed(data, manager, serial);
}

static void region(void *data, Manager *manager, uint32_t serial, int32_t left, int32_t top,
                   int32_t width, int32_t height) {}

static bool prepare_png(struct Capture *capture) {
    png_image image = {.version = PNG_IMAGE_VERSION, .width = capture->width, .height = capture->height,
                       .format = PNG_FORMAT_RGBA, .flags = PNG_IMAGE_FLAG_FAST};
    const int fd = memfd_create("sownteeshell-png", MFD_CLOEXEC);
    if (fd < 0)
        return false;
    FILE *stream = fdopen(fd, "wb");
    if (!stream) {
        close(fd);
        return false;
    }
    const bool ok = png_image_write_to_stdio(&image, stream, 0, capture->pixels, 0, NULL)
            && fflush(stream) == 0 && lseek(fd, 0, SEEK_SET) == 0 && dup2(fd, STDIN_FILENO) >= 0;
    png_image_free(&image);
    fclose(stream);
    return ok;
}

int main(int argc, char **argv) {
    const bool probe = argc == 2 && !strcmp(argv[1], "--probe");
    if (!probe && argc != 5 && argc != 10)
        return EX_USAGE;
    struct wl_display *display = wl_display_connect(NULL);
    if (!display)
        return EX_UNAVAILABLE;
    struct Capture capture = {.pixels = MAP_FAILED};
    struct wl_registry *registry = wl_display_get_registry(display);
    const struct wl_registry_listener globals = {.global = global, .global_remove = removed};
    wl_registry_add_listener(registry, &globals, &capture);
    const bool supported = wl_display_roundtrip(display) >= 0 && capture.manager;
    wl_registry_destroy(registry);
    if (!supported || probe) {
        if (capture.manager)
            umbriel_screen_capture_manager_v1_destroy(capture.manager);
        wl_display_disconnect(display);
        return supported ? 0 : EX_UNAVAILABLE;
    }

    const struct umbriel_screen_capture_manager_v1_listener events = {
        .frame = frame, .cursor = cursor, .ready = ready, .color = color,
        .cancelled = cancelled, .failed = failed, .region = region,
    };
    umbriel_screen_capture_manager_v1_add_listener(capture.manager, &events, &capture);
    const bool confirm = !strcmp(argv[3], "true");
    const bool freeze = !strcmp(argv[4], "true");
    if (argc == 10 && umbriel_screen_capture_manager_v1_get_version(capture.manager) >= 2) {
        umbriel_screen_capture_manager_v1_capture_region(
            capture.manager, 1, confirm, freeze, 0, 0, 0, 0, strtoul(argv[5], NULL, 10),
            wl_fixed_from_double(strtod(argv[6], NULL)), wl_fixed_from_double(strtod(argv[7], NULL)),
            !strcmp(argv[8], "true"), !strcmp(argv[9], "true"));
    } else {
        umbriel_screen_capture_manager_v1_capture(capture.manager, 1, UMBRIEL_SCREEN_CAPTURE_MANAGER_V1_KIND_REGION,
                                                 "", NULL, confirm, freeze, 0, 0, 0, 0);
    }
    while (!capture.done && wl_display_dispatch(display) >= 0) {}
    umbriel_screen_capture_manager_v1_destroy(capture.manager);
    wl_display_roundtrip(display);
    wl_display_disconnect(display);
    if (capture.cancelled)
        return 0;
    if (capture.pixels == MAP_FAILED)
        return 1;
    const bool encoded = prepare_png(&capture);
    munmap(capture.pixels, (size_t)capture.width * capture.height * 4);
    if (!encoded)
        return 1;
    const char *action = "default";
    if (capture.action == UMBRIEL_SCREEN_CAPTURE_MANAGER_V1_ACTION_COPY)
        action = "copy";
    else if (capture.action == UMBRIEL_SCREEN_CAPTURE_MANAGER_V1_ACTION_SAVE)
        action = "save";
    execlp("bash", "bash", argv[1], argv[2], action, NULL);
    return 1;
}
