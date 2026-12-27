#include <notify.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <dlfcn.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>
#include <mach-o/dyld.h>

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

typedef struct {
    int awake;
    int unlocked;
} ModeState;

static ModeState nextMode(ModeState cur, int ac, int percent,
                          int enableAwake, int disableAwake,
                          int enableUnlock, int disableUnlock) {
    ModeState out = {0, 0};
    if (disableAwake || !policy(ac, percent)) {
        return out;
    }
    int wantUnlock = !disableUnlock && (cur.unlocked || enableUnlock);
    int wantAwake = cur.awake || enableAwake || wantUnlock;
    out.awake = wantAwake ? 1 : 0;
    out.unlocked = (out.awake && wantUnlock) ? 1 : 0;
    return out;
}

static int shouldLockLid(int awake, int unlocked, int closed, int lidLocked) {
    return awake && !unlocked && closed && !lidLocked;
}

static int shouldKeepDisplayAwake(int unlocked, int closed) {
    return unlocked && !closed;
}

static void setDisplayAwake(int keepDisplayAwake, IOPMAssertionID *assertion) {
    if (keepDisplayAwake) {
        if (*assertion == kIOPMNullAssertionID) {
            if (IOPMAssertionCreateWithName(
                    kIOPMAssertionTypePreventUserIdleDisplaySleep,
                    kIOPMAssertionLevelOn,
                    CFSTR("MacUp Keep unlocked"),
                    assertion) != kIOReturnSuccess) {
                *assertion = kIOPMNullAssertionID;
            }
        }
    } else if (*assertion != kIOPMNullAssertionID) {
        IOPMAssertionRelease(*assertion);
        *assertion = kIOPMNullAssertionID;
    }
}

static int readPref(CFStringRef key) {
    Boolean exists = false;
    Boolean value = CFPreferencesGetAppBooleanValue(key, CFSTR("com.osbyrne.macup"), &exists);
    return exists && value;
}

static char *selfPath(void) {
    uint32_t size = 0;
    _NSGetExecutablePath(NULL, &size);
    char *path = malloc(size);
    if (!path) return NULL;
    if (_NSGetExecutablePath(path, &size)) return NULL;
    return path;
}

static int restoreSleepIfDisabled(void) {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if (!root) return power(0);
    int current = readValue(root, CFSTR("SleepDisabled"));
    IOObjectRelease(root);
    if (current == 0) return 0;
    return power(0);
}

static int monitor(void) {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    io_service_t battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    void *lib = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login",RTLD_LAZY);
    int (*lock)(void) = lib ? dlsym(lib,"SACLockScreenImmediate") : NULL;
    if (!root || !battery || !lock) return 1;
    int on, off, state, unlockOn, unlockOff, unlockState, agentPid, changed;
    if (notify_register_check("com.osbyrne.macup.on",&on) ||
        notify_register_check("com.osbyrne.macup.off",&off) ||
        notify_register_check("com.osbyrne.macup.state",&state) ||
        notify_register_check("com.osbyrne.macup.unlock.on",&unlockOn) ||
        notify_register_check("com.osbyrne.macup.unlock.off",&unlockOff) ||
        notify_register_check("com.osbyrne.macup.unlock.state",&unlockState) ||
        notify_register_check("com.osbyrne.macup.pid",&agentPid) ||
        notify_check(on,&changed) || notify_check(off,&changed) ||
        notify_check(unlockOn,&changed) || notify_check(unlockOff,&changed)) return 1;
    int initialSleepDisabled = readValue(root, CFSTR("SleepDisabled"));
    if (initialSleepDisabled < 0 || (initialSleepDisabled != 0 && power(0))) return 1;
    notify_set_state(state,0);
    notify_set_state(unlockState,0);
    notify_set_state(agentPid,(uint64_t)getpid());
    notify_post("com.osbyrne.macup.state");
    notify_post("com.osbyrne.macup.unlock.state");
    notify_post("com.osbyrne.macup.pid");
    ModeState mode = {0, 0};
    int lidLocked = 0, displaySlept = 0, tick = 0;
    IOPMAssertionID displayAssertion = kIOPMNullAssertionID;
    int startup = readPref(CFSTR("activateAtStartup"));
    while (!stopping) {
        int enable, disable, enableUnlock, disableUnlock;
        if (notify_check(on,&enable) || notify_check(off,&disable) ||
            notify_check(unlockOn,&enableUnlock) || notify_check(unlockOff,&disableUnlock)) {
            setDisplayAwake(0, &displayAssertion);
            return 1;
        }
        if (startup) {
            enable = 1;
            startup = 0;
        }
        if (!mode.awake && !enable && !enableUnlock) {
            usleep(250000);
            continue;
        }
        int anySignal = enable || disable || enableUnlock || disableUnlock;
        if (anySignal || tick++ % 8 == 0) {
            int ac = readValue(battery,CFSTR("ExternalConnected"));
            int percent = readValue(battery,CFSTR("CurrentCapacity"));
            ModeState desired = nextMode(mode, ac, percent, enable, disable, enableUnlock, disableUnlock);
            int closedNow = readValue(root,CFSTR("AppleClamshellState"));
            if (closedNow < 0) {
                setDisplayAwake(0, &displayAssertion);
                return 1;
            }
            int keepDisplay = shouldKeepDisplayAwake(desired.unlocked, closedNow);
            setDisplayAwake(keepDisplay, &displayAssertion);
            if (keepDisplay && displayAssertion == kIOPMNullAssertionID) {
                desired = mode;
                desired.unlocked = 0;
            }
            int current = readValue(root,CFSTR("SleepDisabled"));
            if (current < 0) {
                setDisplayAwake(0, &displayAssertion);
                notify_set_state(agentPid, 0);
                notify_post("com.osbyrne.macup.pid");
                return 1;
            }
            if (current != desired.awake) {
                if (power(desired.awake) || readValue(root,CFSTR("SleepDisabled")) != desired.awake) {
                    setDisplayAwake(0, &displayAssertion);
                    if (desired.awake == 1 && current == 0) {
                        desired.awake = 0;
                        desired.unlocked = 0;
                    } else {
                        notify_set_state(agentPid, 0);
                        notify_post("com.osbyrne.macup.pid");
                        return 1;
                    }
                }
            }
            int awakeChanged = (mode.awake != desired.awake);
            int unlockChanged = (mode.unlocked != desired.unlocked);
            mode = desired;
            notify_set_state(state, mode.awake);
            notify_set_state(unlockState, mode.unlocked);
            if (awakeChanged || enable || disable) {
                notify_post("com.osbyrne.macup.state");
            }
            if (unlockChanged || enableUnlock || disableUnlock || awakeChanged) {
                notify_post("com.osbyrne.macup.unlock.state");
            }
            if (!mode.awake) lidLocked = displaySlept = 0;
        }
        if (mode.awake) {
            int closed = readValue(root,CFSTR("AppleClamshellState"));
            if (closed < 0) {
                setDisplayAwake(0, &displayAssertion);
                return 1;
            }
            if (!closed) {
                lidLocked = 0;
                displaySlept = 0;
            } else {
                if (shouldLockLid(mode.awake, mode.unlocked, closed, lidLocked)) {
                    lock();
                    setDisplayAwake(0, &displayAssertion);
                    run((char *[]){"/usr/bin/pmset","displaysleepnow",NULL});
                    lidLocked = 1;
                    displaySlept = 1;
                } else if (mode.unlocked && !displaySlept) {
                    // Keep unlocked keeps the session alive, but the panel
                    // should not stay lit (or attract attention) in a bag.
                    // Drop the lid-open assertion before asking for sleep.
                    setDisplayAwake(0, &displayAssertion);
                    run((char *[]){"/usr/bin/pmset","displaysleepnow",NULL});
                    displaySlept = 1;
                }
            }
            // An assertion taken while the lid was open must not keep the
            // internal panel awake after the lid closes.
            setDisplayAwake(shouldKeepDisplayAwake(mode.unlocked, closed), &displayAssertion);
        }
        usleep(250000);
    }
    setDisplayAwake(0, &displayAssertion);
    notify_set_state(state, 0);
    notify_set_state(unlockState, 0);
    notify_set_state(agentPid, 0);
    notify_post("com.osbyrne.macup.state");
    notify_post("com.osbyrne.macup.unlock.state");
    notify_post("com.osbyrne.macup.pid");
    return 0;
}

static int runTests(void) {
    if (policy(0,10) || policy(0,0) || !policy(0,11) || !policy(1,5)
        || policy(-1,95) || policy(0,-1) || policy(0,101)) return 1;

    ModeState off = {0, 0};
    ModeState awakeOnly = {1, 0};
    ModeState both = {1, 1};

    // Enabling Keep awake keeps unlock off
    ModeState s = nextMode(off, 1, 50, 1, 0, 0, 0);
    if (s.awake != 1 || s.unlocked != 0) return 1;

    // Enabling Keep unlocked also enables Keep awake
    s = nextMode(off, 1, 50, 0, 0, 1, 0);
    if (s.awake != 1 || s.unlocked != 1) return 1;

    // Disabling Keep unlocked leaves Keep awake on
    s = nextMode(both, 1, 50, 0, 0, 0, 1);
    if (s.awake != 1 || s.unlocked != 0) return 1;

    // Disabling Keep awake disables both
    s = nextMode(both, 1, 50, 0, 1, 0, 0);
    if (s.awake != 0 || s.unlocked != 0) return 1;

    // Low battery disables both
    s = nextMode(both, 0, 10, 0, 0, 0, 0);
    if (s.awake != 0 || s.unlocked != 0) return 1;

    // Low battery blocks enabling Keep unlocked
    s = nextMode(off, 0, 10, 0, 0, 1, 0);
    if (s.awake != 0 || s.unlocked != 0) return 1;

    // Enabling Keep unlocked from awakeOnly turns both on
    s = nextMode(awakeOnly, 0, 50, 0, 0, 1, 0);
    if (s.awake != 1 || s.unlocked != 1) return 1;

    // Lid lock behavior
    if (!shouldLockLid(1, 0, 1, 0)) return 1;
    if (shouldLockLid(1, 0, 1, 1)) return 1;
    if (shouldLockLid(1, 1, 1, 0)) return 1;
    if (shouldLockLid(0, 0, 1, 0)) return 1;
    if (shouldLockLid(1, 0, 0, 0)) return 1;

    // The display assertion must not survive a closed lid
    if (!shouldKeepDisplayAwake(1, 0)) return 1;
    if (shouldKeepDisplayAwake(1, 1)) return 1;
    if (shouldKeepDisplayAwake(0, 0)) return 1;

    return 0;
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1],"--test")) {
        return runTests();
    }
    signal(SIGTERM,stop);
    signal(SIGINT,stop);
    signal(SIGHUP,stop);
    if (argc == 2 && !strcmp(argv[1],"--monitor")) return monitor();
    pid_t child;
    int status = 1;
    char *self = selfPath();
    if (!self) return 1;
    if (!posix_spawn(&child,self,NULL,NULL,(char *[]){self,"--monitor",NULL},environ)) {
        for (;;) {
            if (stopping) kill(child,SIGTERM);
            pid_t result = waitpid(child,&status,WNOHANG);
            if (result == child || (result < 0 && errno != EINTR)) break;
            usleep(200000);
        }
    }
    return restoreSleepIfDisabled() || status;
}
