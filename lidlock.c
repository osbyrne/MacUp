#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int lid(io_service_t root) {
    CFTypeRef value = IORegistryEntryCreateCFProperty(root, CFSTR("AppleClamshellState"), NULL, 0);
    if (!value) return -1;
    int closed = CFEqual(value, kCFBooleanTrue);
    CFRelease(value);
    return closed;
}

int main(int argc, char **argv) {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if (!root || lid(root) < 0) return 1;
    void *lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY);
    int (*lock)(void) = lib ? dlsym(lib, "SACLockScreenImmediate") : NULL;
    if (argc > 1 && !strcmp(argv[1], "--check")) {
        printf("lid closed=%d lock available=%d\n", lid(root), lock != NULL);
        return !lock;
    }
    int previous = 0;
    for (;;) {
        int closed = lid(root);
        if (closed == 1 && !previous) {
            if (lock) lock();
            system("/usr/bin/pmset displaysleepnow");
        }
        if (closed >= 0) previous = closed;
        usleep(250000);
    }
}
