#include <notify.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>

extern char **environ;
static volatile sig_atomic_t stopping;
static void stop(int sig) { stopping = sig; }

static int run(char **argv) {
    pid_t pid;
    if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ)) return -1;
    int status;
    while (waitpid(pid, &status, 0) < 0) if (errno != EINTR) return -1;
    return status;
}

static int power(int awake) {
    return run((char *[]){"/usr/bin/sudo","-n","/usr/bin/pmset","-a","disablesleep",awake ? "1" : "0",NULL});
}

static int readValue(io_service_t device, CFStringRef key) {
    CFTypeRef v = IORegistryEntryCreateCFProperty(device,key,NULL,0);
    if (!v) return -1;
    int n = -1;
    if (CFGetTypeID(v) == CFBooleanGetTypeID()) n = CFBooleanGetValue(v);
    else if (CFGetTypeID(v) == CFNumberGetTypeID()) CFNumberGetValue(v,kCFNumberIntType,&n);
    CFRelease(v);
    return n;
}

static int policy(int ac, int percent) {
    return ac == 1 || (ac == 0 && percent > 10 && percent <= 100);
}

static int monitor(void) {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    io_service_t battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    void *lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login",RTLD_LAZY);
    int (*lock)(void) = lib ? dlsym(lib,"SACLockScreenImmediate") : NULL;
    if (!root || !battery || !lock) return 1;
    int on, off, state, changed;
    if (notify_register_check("com.osbyrne.wakemac.on",&on) ||
        notify_register_check("com.osbyrne.wakemac.off",&off) ||
        notify_register_check("com.osbyrne.wakemac.state",&state) ||
        notify_check(on,&changed) || notify_check(off,&changed) || power(0)) return 1;
    notify_set_state(state,0);
    int previous = 0, tick = 0, awake = 0;
    while (!stopping) {
        if (getppid() == 1) return power(0);
        int enable, disable;
        if (notify_check(on,&enable) || notify_check(off,&disable)) return 1;
        if (!awake && !enable) {
            usleep(250000);
            continue;
        }
        int closed = readValue(root,CFSTR("AppleClamshellState"));
        if (closed < 0) return 1;
        if (closed && !previous) {
            lock();
            run((char *[]){"/usr/bin/pmset","displaysleepnow",NULL});
        }
        previous = closed;
        if (enable || disable || tick++ % 8 == 0) {
            int ac = readValue(battery,CFSTR("ExternalConnected"));
            int percent = readValue(battery,CFSTR("CurrentCapacity"));
            int desired = !disable && policy(ac,percent);
            int current = readValue(root,CFSTR("SleepDisabled"));
            if (current < 0 || (current != desired && power(desired))) return 1;
            if (readValue(root,CFSTR("SleepDisabled")) != desired) return 1;
            awake = desired;
            notify_set_state(state,awake);
            if (!awake) {
                previous = 0;
                run((char *[]){"/usr/bin/open","-gj","-b","com.osbyrne.wakemac",NULL});
            }
        }
        usleep(250000);
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1],"--test")) {
        return policy(0,10) || policy(0,0) || !policy(0,11) || !policy(1,5)
            || policy(-1,95) || policy(0,-1) || policy(0,101);
    }
    signal(SIGTERM,stop);
    signal(SIGINT,stop);
    signal(SIGHUP,stop);
    if (argc == 2 && !strcmp(argv[1],"--monitor")) return monitor();
    pid_t child;
    int status = 1;
    if (!posix_spawn(&child,argv[0],NULL,NULL,(char *[]){argv[0],"--monitor",NULL},environ)) {
        for (;;) {
            if (stopping) kill(child,SIGTERM);
            pid_t result = waitpid(child,&status,WNOHANG);
            if (result == child || (result < 0 && errno != EINTR)) break;
            usleep(200000);
        }
    }
    return power(0) || status;
}
