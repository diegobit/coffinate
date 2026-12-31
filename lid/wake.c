// Root-only, one-shot wake helper. Never accepts paths, commands or other owners.
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <IOKit/pwr_mgt/IOPMKeys.h>
#include <stdlib.h>
#include <unistd.h>
#include <time.h>

int main(int argc, char **argv) {
    if (argc != 2 || !*argv[1]) return 2;
    char *end;
    long long at = strtoll(argv[1], &end, 10);
    if (*end || (at && (at <= time(NULL) || at > 32503680000LL))) return 2;
    if (geteuid()) return 3;
    CFStringRef owner = CFSTR("com.diegobit.coffinate.night");
    CFStringRef type = CFSTR(kIOPMAutoWake);
    CFArrayRef list = IOPMCopyScheduledPowerEvents();
    int found = 0;
    for (CFIndex i = 0; list && i < CFArrayGetCount(list); i++) {
        CFDictionaryRef event = CFArrayGetValueAtIndex(list, i);
        CFStringRef name = CFDictionaryGetValue(event, CFSTR(kIOPMPowerEventAppNameKey));
        CFStringRef kind = CFDictionaryGetValue(event, CFSTR(kIOPMPowerEventTypeKey));
        CFDateRef date = CFDictionaryGetValue(event, CFSTR(kIOPMPowerEventTimeKey));
        if (!name || !kind || !date || !CFEqual(name, owner) || !CFEqual(kind, type)) continue;
        if (at && CFDateGetAbsoluteTime(date) + kCFAbsoluteTimeIntervalSince1970 == at) found = 1;
        else if (IOPMCancelScheduledPowerEvent(date, owner, type) != kIOReturnSuccess) return 4;
    }
    if (!at || found) return 0;
    CFDateRef date = CFDateCreate(NULL, at - kCFAbsoluteTimeIntervalSince1970);
    return IOPMSchedulePowerEvent(date, owner, type) == kIOReturnSuccess ? 0 : 5;
}
