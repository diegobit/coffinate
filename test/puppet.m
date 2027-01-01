// Test-only: loaded into a test instance of Coffinate, it works the menu and answers the dialogs
// from commands on a FIFO, so nothing appears on the screen. Never part of the app.
// See drive.sh for the commands.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <CoreAudio/CoreAudio.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <IOKit/pwr_mgt/IOPM.h>
#import <IOKit/ps/IOPowerSources.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>

static NSMutableString *said;
static NSMutableArray<NSString *> *answers;
static NSString *dialogPng;
static NSEvent *nextKey;
static NSEvent *fakeCurrentEvent;
static NSMenu *appMenu;
static IMP realNextEvent;
static IMP realCurrentEvent;
static IMP realSetDelegate;

// Exercise the installed listener with the SDK's real message number.
static IOServiceInterestCallback lidListener;
static void *lidContext;
static kern_return_t keepInterest(IONotificationPortRef port, io_service_t service,
                                 const io_name_t type, IOServiceInterestCallback callback,
                                 void *context, io_object_t *token) {
  kern_return_t result = IOServiceAddInterestNotification(port, service, type, callback, context, token);
  if (result == KERN_SUCCESS && !strcmp(type, kIOGeneralInterest) && IOObjectConformsTo(service, "IOPMrootDomain")) {
    lidListener = callback;
    lidContext = context;
  }
  return result;
}

// The app's own listener for the sound output, to call without changing the output.
static AudioObjectPropertyListenerBlock audioListener;
static OSStatus keepListener(AudioObjectID o, const AudioObjectPropertyAddress *a, dispatch_queue_t q, AudioObjectPropertyListenerBlock b) {
  audioListener = b;
  return AudioObjectAddPropertyListenerBlock(o, a, q, b);
}
// Exercise the real session and power dictionary readers without locking or sleeping the Mac.
static BOOL atDesk;
static CFStringRef powerSource;
static CFStringRef testPowerSource(CFTypeRef info) {
  return powerSource ?: IOPSGetProvidingPowerSourceType(info);
}
static CFDictionaryRef testSession(void) {
  if (!getenv("COFFINATE_TEST_AWAY")) return CGSessionCopyCurrentDictionary();
  return CFBridgingRetain(@{@"kCGSSessionOnConsoleKey": @YES, @"CGSSessionScreenIsLocked": @(!atDesk)});
}
static boolean_t testDisplayAsleep(CGDirectDisplayID display) {
  return getenv("COFFINATE_TEST_AWAY") ? false : CGDisplayIsAsleep(display);
}
static CFTimeInterval testIdle(CGEventSourceStateID state, CGEventType type) {
  return getenv("COFFINATE_TEST_AWAY") ? 900 : CGEventSourceSecondsSinceLastEventType(state, type);
}
static IOReturn testAssertions(CFDictionaryRef *out) {
  const char *path = getenv("COFFINATE_TEST_AWAY");
  if (!path) return IOPMCopyAssertionsByProcess(out);
  NSDictionary *own = @{@"AssertType": @"PreventUserIdleSystemSleep", @"AssertLevel": @255};
  NSDictionary *other = @{@"AssertType": @"NoIdleSleepAssertion", @"AssertName": @"Playing audio",
                          @"AssertLevel": access(path, F_OK) == 0 ? @255 : @0};
  NSDictionary *display = @{@"Process Name": @"powerd", @"AssertType": @"PreventUserIdleSystemSleep",
                            @"AssertName": @"Powerd - Prevent sleep while display is on", @"AssertLevel": @255};
  NSDictionary *disk = @{@"AssertType": @"ExternalMedia", @"AssertLevel": @255};
  *out = CFBridgingRetain(@{@(getpid()): @[own], @1: @[other], @2: @[display, disk]});
  return kIOReturnSuccess;
}
static IOReturn testCreate(CFStringRef type, CFStringRef name, CFStringRef details, CFStringRef reason,
                           CFStringRef bundle, CFTimeInterval timeout, CFStringRef action, IOPMAssertionID *out) {
  const char *path = getenv("COFFINATE_TEST_REFUSE_POWER");
  if (path && access(path, F_OK) == 0) return kIOReturnError;
  return IOPMAssertionCreateWithDescription(type, name, details, reason, bundle, timeout, action, out);
}
__attribute__((used, section("__DATA,__interpose"))) static struct { const void *to, *from; } swaps[] = {
  {testCreate, IOPMAssertionCreateWithDescription},
  {testPowerSource, IOPSGetProvidingPowerSourceType},
  {keepInterest, IOServiceAddInterestNotification},
  {keepListener, AudioObjectAddPropertyListenerBlock},
  {testSession, CGSessionCopyCurrentDictionary},
  {testDisplayAsleep, CGDisplayIsAsleep},
  {testIdle, CGEventSourceSecondsSinceLastEventType},
  {testAssertions, IOPMCopyAssertionsByProcess}
};

static NSStatusItem *statusItem(void) {
  for (NSWindow *w in NSApp.windows)
    if ([w respondsToSelector:NSSelectorFromString(@"statusItem")]) return [w valueForKey:@"statusItem"];
  return nil;
}

static BOOL writePng(NSView *v, NSString *path) {
  NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
  [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
  return [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
}

static void describe(NSMenu *m, NSString *indent) {
  for (NSMenuItem *i in m.itemArray) {
    if (i.separatorItem) { [said appendFormat:@"%@-\n", indent]; continue; }
    [said appendFormat:@"%@%@%@%@\n", indent, i.state ? @"[x] " : @"", i.title, i.enabled ? @"" : @"  (text)"];
    if (i.submenu) describe(i.submenu, [indent stringByAppendingString:@"    "]);
  }
}

static NSArray<NSControl *> *controls(NSView *v) {
  if (!v) return @[];
  if ([v isKindOfClass:NSTextField.class]) return ((NSTextField *)v).editable ? @[(NSControl *)v] : @[];
  if ([v isKindOfClass:NSButton.class]) return @[(NSControl *)v];
  NSMutableArray *all = [NSMutableArray array];
  for (NSView *s in v.subviews) [all addObjectsFromArray:controls(s)];
  return all;
}

static NSModalResponse runModal(NSAlert *a, SEL _cmd) {
  [said appendFormat:@"DIALOG %@ | %@\n", a.messageText, [a.informativeText stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
  NSArray<NSControl *> *fields = controls(a.accessoryView);
  for (NSControl *c in fields) {
    if ([c isKindOfClass:NSPopUpButton.class]) [said appendFormat:@"  CHOICES %@\n", [((NSPopUpButton *)c).itemTitles componentsJoinedByString:@" ; "]];
    else [said appendFormat:@"  FIELD %@\n", [c isKindOfClass:NSButton.class] ? ((NSButton *)c).title : c.stringValue];
  }
  NSString *answer = answers.firstObject;
  if (answer) [answers removeObjectAtIndex:0];
  NSModalResponse result = NSAlertFirstButtonReturn;
  if ([answer isEqual:@"CANCEL"]) result = NSAlertSecondButtonReturn;
  else if (answer) {
    NSArray<NSString *> *parts = [answer componentsSeparatedByString:@";"];
    for (NSUInteger i = 0; i < parts.count && i < fields.count; i++) {
      if (!parts[i].length) continue;
      if ([fields[i] isKindOfClass:NSPopUpButton.class]) {
        [(NSPopUpButton *)fields[i] selectItemWithTitle:parts[i]];
        if (((NSPopUpButton *)fields[i]).indexOfSelectedItem < 0) [said appendFormat:@"  NO CHOICE %@\n", parts[i]];
      } else if ([fields[i] isKindOfClass:NSButton.class]) ((NSButton *)fields[i]).state = [parts[i] isEqual:@"on"];
      else fields[i].stringValue = parts[i];
    }
  }
  if (dialogPng) { [a layout]; a.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua]; writePng(a.window.contentView, dialogPng); dialogPng = nil; }
  return result;
}

static NSModalResponse runPanel(NSSavePanel *p, SEL _cmd) {
  [said appendFormat:@"PANEL %@\n", p.message];
  NSString *answer = answers.firstObject;
  if (answer) [answers removeObjectAtIndex:0];
  if (!answer || [answer isEqual:@"CANCEL"]) return NSModalResponseCancel;
  objc_setAssociatedObject(p, "answer", [NSURL fileURLWithPath:answer], OBJC_ASSOCIATION_RETAIN);
  return NSModalResponseOK;
}
static NSURL *panelUrl(NSSavePanel *p, SEL _cmd) { return objc_getAssociatedObject(p, "answer"); }

// Notifications are written to the log instead of shown, and nobody is asked for permission.
static void authorize(id self, SEL _cmd, UNAuthorizationOptions options, void (^done)(BOOL, NSError *)) {
  fprintf(stderr, "asked to notify\n");
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ done(YES, nil); });
}
static void addNotice(id self, SEL _cmd, UNNotificationRequest *r, id done) { fprintf(stderr, "notice: %s | %s\n", r.content.title.UTF8String, r.content.body.UTF8String); }

static void nothing(id self, SEL _cmd, BOOL force) {}
static void showHidden(NSWindow *w, SEL _cmd, id sender) { w.alphaValue = 0; w.ignoresMouseEvents = YES; [w orderFrontRegardless]; }
static NSEvent *nextEvent(id self, SEL _cmd, NSEventMask mask, NSDate *until, NSRunLoopMode mode, BOOL take) {
  if (nextKey) { NSEvent *e = nextKey; nextKey = nil; return e; }
  return ((NSEvent *(*)(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL))realNextEvent)(self, _cmd, mask, until, mode, take);
}
static NSEvent *currentEvent(id self, SEL _cmd) {
  if (fakeCurrentEvent) return fakeCurrentEvent;
  return ((NSEvent *(*)(id, SEL))realCurrentEvent)(self, _cmd);
}
static void trackMenuDelegate(NSMenu *self, SEL _cmd, id delegate) {
  if (delegate && [NSStringFromClass([delegate class]) isEqual:@"CoffinateTarget"]) appMenu = self;
  ((void (*)(id, SEL, id))realSetDelegate)(self, _cmd, delegate);
}

static void hotKey(void) {
  EventRef e; EventHotKeyID hot = {0x434F4646, 1};
  CreateEvent(NULL, kEventClassKeyboard, kEventHotKeyPressed, 0, 0, &e);
  SetEventParameter(e, kEventParamDirectObject, typeEventHotKeyID, sizeof hot, &hot);
  [said appendFormat:@"hot key handled: %d\n", (int)SendEventToEventTarget(e, GetApplicationEventTarget())];
  ReleaseEvent(e);
}

static NSWindow *settingsWindow(void) {
  for (NSWindow *w in NSApp.windows)
    if ([w.identifier isEqual:@"CoffinateSettingsWindow"]) return w;
  return nil;
}

static NSView *findView(NSView *v, NSString *ident) {
  if (!v) return nil;
  if ([v.identifier isEqual:ident]) return v;
  for (NSView *s in v.subviews) {
    NSView *hit = findView(s, ident);
    if (hit) return hit;
  }
  return nil;
}

static void describeMenuKeys(NSMenu *m, NSString *prefix) {
  for (NSMenuItem *i in m.itemArray) {
    if (i.separatorItem) continue;
    NSString *p = prefix.length ? [NSString stringWithFormat:@"%@/%@", prefix, i.title] : i.title;
    if (i.keyEquivalent.length) [said appendFormat:@"%@ [%@]\n", p, i.keyEquivalent];
    if (i.submenu) describeMenuKeys(i.submenu, p);
  }
}

static void perform(NSString *line) {
  NSRange r = [line rangeOfString:@" "];
  NSString *cmd = r.length ? [line substringToIndex:r.location] : line, *arg = r.length ? [line substringFromIndex:r.location + 1] : @"";
  NSMenu *menu = statusItem().menu ?: appMenu;
  if ([cmd isEqual:@"menu"]) {
    [(id<NSMenuDelegate>)menu.delegate menuNeedsUpdate:menu];
    describe(menu, @"");
    [said appendFormat:@"BAR <%@>\n", statusItem().button.title];
  } else if ([cmd isEqual:@"tracking"]) {
    [NSNotificationCenter.defaultCenter postNotificationName:arg.boolValue ? NSMenuDidBeginTrackingNotification : NSMenuDidEndTrackingNotification object:menu];
  } else if ([cmd isEqual:@"headline"]) {
    [said appendFormat:@"%@\n", [menu itemAtIndex:0].title];
  } else if ([cmd isEqual:@"power"]) {
    powerSource = [arg isEqual:@"battery"] ? CFSTR("Battery Power") : CFSTR("AC Power");
  } else if ([cmd isEqual:@"desk"]) {
    atDesk = arg.boolValue;
    [NSWorkspace.sharedWorkspace.notificationCenter postNotificationName:NSWorkspaceScreensDidWakeNotification object:NSWorkspace.sharedWorkspace];
  } else if ([cmd isEqual:@"icon-size"]) {
    NSStatusBarButton *button = statusItem().button;
    NSSize size = button.image.size;
    [said appendFormat:@"%.0fx%.0f width=%.0f\n", size.width, size.height, button.frame.size.width];
  } else if ([cmd isEqual:@"rightclick"]) {
    NSStatusBarButton *b = statusItem().button;
    fakeCurrentEvent = [NSEvent mouseEventWithType:NSEventTypeRightMouseUp location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:0];
    [NSApp sendAction:b.action to:b.target from:b];
    fakeCurrentEvent = nil;
  } else if ([cmd isEqual:@"pick"]) {
    [(id<NSMenuDelegate>)menu.delegate menuNeedsUpdate:menu];
    NSMenu *at = menu; NSMenuItem *item = nil;
    for (NSString *title in [arg componentsSeparatedByString:@"/"]) { item = [at itemWithTitle:title]; at = item.submenu; }
    if (!item) [said appendFormat:@"NO ITEM %@\n", arg];
    else if (!item.enabled) [said appendFormat:@"DISABLED %@\n", arg];
    else [NSApp sendAction:item.action to:item.target from:item];
  } else if ([cmd isEqual:@"answer"]) [answers addObject:arg];
  else if ([cmd isEqual:@"dialogpng"]) dialogPng = arg;
  else if ([cmd isEqual:@"png"]) writePng(statusItem().button, arg);
  else if ([cmd isEqual:@"hotkey"]) hotKey();
  else if ([cmd isEqual:@"press"]) {  // press CODE FLAGS CHARS, for the shortcut dialog
    NSArray *p = [arg componentsSeparatedByString:@" "];
    nextKey = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:strtoul([p[1] UTF8String], 0, 0) timestamp:0 windowNumber:0
      context:nil characters:p[2] charactersIgnoringModifiers:p[2] isARepeat:NO keyCode:[p[0] intValue]];
  } else if ([cmd isEqual:@"note"]) [NSWorkspace.sharedWorkspace.notificationCenter postNotificationName:arg object:NSWorkspace.sharedWorkspace];
  else if ([cmd isEqual:@"event"]) {  // event CODE [TEXT]: the Apple event of a script command, to ourselves
    OSType code = CFSwapInt32HostToBig(*(const OSType *)[arg substringToIndex:4].UTF8String);
    NSAppleEventDescriptor *e = [NSAppleEventDescriptor appleEventWithEventClass:'Coff' eventID:code targetDescriptor:NSAppleEventDescriptor.currentProcessDescriptor returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
    if (arg.length > 5) [e setParamDescriptor:[NSAppleEventDescriptor descriptorWithString:[arg substringFromIndex:5]] forKeyword:'Cfor'];
    NSError *error = nil;
    NSAppleEventDescriptor *r = [e sendEventWithOptions:NSAppleEventSendWaitForReply timeout:5 error:&error];
    NSAppleEventDescriptor *bad = [r paramDescriptorForKeyword:keyErrorNumber], *why = [r paramDescriptorForKeyword:keyErrorString];
    if (error) [said appendFormat:@"not sent: %@\n", error];
    else if (bad.int32Value) [said appendFormat:@"error %d: %@\n", bad.int32Value, why.stringValue];
    else [said appendFormat:@"%@\n", [r paramDescriptorForKeyword:keyDirectObject].stringValue ?: @"nothing"];
  } else if ([cmd isEqual:@"lid"]) {
    if (lidListener) {
      lidListener(lidContext, IO_OBJECT_NULL, kIOPMMessageClamshellStateChange, NULL);
      [said appendString:@"lid announced\n"];
    }
  } else if ([cmd isEqual:@"audio"]) {
    if (audioListener) { AudioObjectPropertyAddress a = {kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0}; audioListener(1, &a); [said appendString:@"audio announced\n"]; }
    else [said appendString:@"nobody listens\n"];
  } else if ([cmd isEqual:@"windows"]) { for (NSWindow *w in NSApp.windows) [said appendFormat:@"%@ visible=%d\n", w.className, w.visible]; }
  else if ([cmd isEqual:@"mainmenu"]) { if (NSApp.mainMenu) describeMenuKeys(NSApp.mainMenu, @""); }
  else if ([cmd isEqual:@"tabs"]) {
    NSWindow *w = settingsWindow();
    NSTabViewController *tvc = (NSTabViewController *)w.contentViewController;
    if (!tvc) [said appendString:@"NO SETTINGS\n"];
    else {
      NSMutableArray *names = [NSMutableArray array];
      for (NSTabViewItem *ti in tvc.tabViewItems) [names addObject:ti.label ?: @""];
      NSString *sel = tvc.tabViewItems[tvc.selectedTabViewItemIndex].label ?: @"";
      [said appendFormat:@"TABS %@ (selected: %@)\n", [names componentsJoinedByString:@" | "], sel];
    }
  } else if ([cmd isEqual:@"tab"]) {
    NSWindow *w = settingsWindow();
    NSTabViewController *tvc = (NSTabViewController *)w.contentViewController;
    if (!tvc) [said appendString:@"NO SETTINGS\n"];
    else {
      NSInteger idx = -1;
      for (NSUInteger i = 0; i < tvc.tabViewItems.count; i++)
        if ([tvc.tabViewItems[i].label isEqual:arg]) { idx = (NSInteger)i; break; }
      if (idx < 0) [said appendFormat:@"NO TAB %@\n", arg];
      else { tvc.selectedTabViewItemIndex = idx; [said appendFormat:@"TAB %@\n", arg]; }
    }
  } else if ([cmd isEqual:@"control"]) {
    NSWindow *w = settingsWindow();
    NSView *v = findView(w.contentView, arg);
    if (!v) [said appendFormat:@"NO CONTROL %@\n", arg];
    else if ([v isKindOfClass:NSPopUpButton.class]) {
      NSPopUpButton *p = (NSPopUpButton *)v;
      [said appendFormat:@"POPUP %@ selected=%@ enabled=%d hidden=%d items=%@\n", arg, p.titleOfSelectedItem ?: @"", p.enabled, p.hidden, [p.itemTitles componentsJoinedByString:@" ; "]];
    } else if ([v isKindOfClass:NSButton.class]) {
      NSButton *b = (NSButton *)v;
      [said appendFormat:@"BUTTON %@ title=%@ state=%ld enabled=%d hidden=%d\n", arg, b.title ?: @"", (long)b.state, b.enabled, b.hidden];
    } else if ([v isKindOfClass:NSTextField.class]) {
      NSTextField *t = (NSTextField *)v;
      [said appendFormat:@"LABEL %@ text=%@ hidden=%d\n", arg, t.stringValue ?: @"", t.hidden];
    } else [said appendFormat:@"VIEW %@ class=%@ hidden=%d\n", arg, v.className, v.hidden];
  } else if ([cmd isEqual:@"click"]) {
    NSWindow *w = settingsWindow();
    NSView *v = findView(w.contentView, arg);
    if (!v || ![v isKindOfClass:NSButton.class]) [said appendFormat:@"NO BUTTON %@\n", arg];
    else {
      NSButton *b = (NSButton *)v;
      if (!b.enabled) [said appendFormat:@"DISABLED %@\n", arg];
      else [b performClick:nil];
    }
  } else if ([cmd isEqual:@"select"]) {
    NSRange sp = [arg rangeOfString:@" "];
    NSString *ident = sp.length ? [arg substringToIndex:sp.location] : arg;
    NSString *choice = sp.length ? [arg substringFromIndex:sp.location + 1] : @"";
    NSWindow *w = settingsWindow();
    NSView *v = findView(w.contentView, ident);
    if (!v || ![v isKindOfClass:NSPopUpButton.class]) [said appendFormat:@"NO POPUP %@\n", ident];
    else {
      NSPopUpButton *p = (NSPopUpButton *)v;
      [p selectItemWithTitle:choice];
      if (p.indexOfSelectedItem < 0) [said appendFormat:@"NO CHOICE %@\n", choice];
      else [NSApp sendAction:p.action to:p.target from:p];
    }
  } else if ([cmd isEqual:@"type"]) {
    NSRange sp = [arg rangeOfString:@" "];
    NSString *ident = sp.length ? [arg substringToIndex:sp.location] : arg;
    NSString *val = sp.length ? [arg substringFromIndex:sp.location + 1] : @"";
    NSWindow *w = settingsWindow();
    NSView *v = findView(w.contentView, ident);
    if (!v || ![v isKindOfClass:NSTextField.class]) [said appendFormat:@"NO TEXT %@\n", ident];
    else ((NSTextField *)v).stringValue = val;
  } else if ([cmd isEqual:@"close-settings"]) {
    NSWindow *w = settingsWindow();
    if (w) [w performClose:nil];
  } else if ([cmd isEqual:@"cancel-settings"]) {
    NSWindow *w = settingsWindow();
    if (w && [w respondsToSelector:@selector(cancelOperation:)]) [w performSelector:@selector(cancelOperation:) withObject:nil];
  } else if ([cmd isEqual:@"settingspng"]) {
    NSRange sp = [arg rangeOfString:@" "];
    NSString *path = sp.length ? [arg substringToIndex:sp.location] : arg;
    NSString *mode = sp.length ? [arg substringFromIndex:sp.location + 1] : @"light";
    NSWindow *w = settingsWindow();
    if (!w) [said appendString:@"NO SETTINGS\n"];
    else {
      NSAppearance *prev = w.appearance;
      w.appearance = [NSAppearance appearanceNamed:[mode isEqual:@"dark"] ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
      [w display];
      NSView *root = w.contentView.superview ?: w.contentView;
      [root layoutSubtreeIfNeeded];
      [said appendFormat:@"PNG %d\n", writePng(root, path)];
      w.appearance = prev;
      [w display];
    }
  }
  else [said appendFormat:@"what? %@\n", line];
}

__attribute__((constructor)) static void begin(void) {
  const char *dir = getenv("COFFINATE_PUPPET");
  if (!dir) return;
  unsetenv("DYLD_INSERT_LIBRARIES");
  said = [NSMutableString string]; answers = [NSMutableArray array];
  Class app = objc_getClass("NSApplication");
  method_setImplementation(class_getInstanceMethod(app, @selector(activateIgnoringOtherApps:)), (IMP)nothing);
  realNextEvent = method_setImplementation(class_getInstanceMethod(app, @selector(nextEventMatchingMask:untilDate:inMode:dequeue:)), (IMP)nextEvent);
  realCurrentEvent = method_setImplementation(class_getInstanceMethod(app, @selector(currentEvent)), (IMP)currentEvent);
  realSetDelegate = method_setImplementation(class_getInstanceMethod(NSMenu.class, @selector(setDelegate:)), (IMP)trackMenuDelegate);
  method_setImplementation(class_getInstanceMethod(NSAlert.class, @selector(runModal)), (IMP)runModal);
  method_setImplementation(class_getInstanceMethod(NSWindow.class, @selector(makeKeyAndOrderFront:)), (IMP)showHidden);
  method_setImplementation(class_getInstanceMethod(NSSavePanel.class, @selector(runModal)), (IMP)runPanel);
  method_setImplementation(class_getInstanceMethod(NSSavePanel.class, @selector(URL)), (IMP)panelUrl);
  method_setImplementation(class_getInstanceMethod(UNUserNotificationCenter.class, @selector(requestAuthorizationWithOptions:completionHandler:)), (IMP)authorize);
  method_setImplementation(class_getInstanceMethod(UNUserNotificationCenter.class, @selector(addNotificationRequest:withCompletionHandler:)), (IMP)addNotice);
  NSString *in = [@(dir) stringByAppendingPathComponent:@"in"], *out = [@(dir) stringByAppendingPathComponent:@"out"];
  [NSThread detachNewThreadWithBlock:^{
    for (;;) {
      // A FIFO: opening it waits for drive.sh.
      NSMutableData *data = [NSMutableData data]; char part[4096]; size_t n;
      FILE *r = fopen(in.UTF8String, "r"); while (r && (n = fread(part, 1, sizeof part, r)) > 0) [data appendBytes:part length:n]; if (r) fclose(r);
      NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
      if (!text.length) { usleep(100000); continue; }
      dispatch_sync(dispatch_get_main_queue(), ^{
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) if (line.length) perform(line);
        [said appendString:@"."];
      });
      FILE *f = fopen(out.UTF8String, "w"); fputs(said.UTF8String, f); fclose(f);
      said = [NSMutableString string];
    }
  }];
}
