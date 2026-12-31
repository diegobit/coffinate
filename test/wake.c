// Exercise the actual helper against a fake power event store, never as root.
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <assert.h>
#include <unistd.h>
#include <string.h>

static CFMutableArrayRef events;
static int added, removed;
static IOReturn schedule(CFDateRef date, CFStringRef owner, CFStringRef type) {
    const void *keys[] = {CFSTR("time"), CFSTR("scheduledby"), CFSTR("eventtype")};
    const void *values[] = {date, owner, type};
    CFDictionaryRef row = CFDictionaryCreate(NULL, keys, values, 3,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFArrayAppendValue(events, row);
    CFRelease(row);
    added++;
    return 0;
}
static IOReturn cancel(CFDateRef date, CFStringRef owner, CFStringRef type) {
    assert(CFEqual(owner, CFSTR("com.diegobit.coffinate.night")));
    assert(CFEqual(type, CFSTR("wake")));
    for (CFIndex i = 0; i < CFArrayGetCount(events); i++) {
        CFDictionaryRef row = CFArrayGetValueAtIndex(events, i);
        if (CFDictionaryGetValue(row, CFSTR("time")) == date) {
            CFArrayRemoveValueAtIndex(events, i);
            removed++;
            return 0;
        }
    }
    return 1;
}

#define main helper
#define geteuid() 0
#define IOPMCopyScheduledPowerEvents() CFArrayCreateCopy(NULL, events)
#define IOPMSchedulePowerEvent schedule
#define IOPMCancelScheduledPowerEvent cancel
#include "../lid/wake.c"
#undef main

static int run(char *arg) { return helper(2, (char*[]){"wake",arg,NULL}); }
int main(void) {
    events = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    schedule(CFDateCreate(NULL, 2000000000), CFSTR("another.app"), CFSTR("wake"));
    assert(run("-1") == 2 && run("0xyz") == 2 && run("1") == 2);
    assert(run("3000000000") == 0 && added == 2 && removed == 0);
    assert(run("3000000000") == 0 && added == 2 && removed == 0);
    assert(run("3000000600") == 0 && added == 3 && removed == 1);
    assert(run("0") == 0 && CFArrayGetCount(events) == 1 && removed == 2);
    assert(run("0") == 0 && removed == 2);
}
