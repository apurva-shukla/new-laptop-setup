// BTT launches this on a device-scoped B press. No resident keyboard monitor.
#import <Cocoa/Cocoa.h>
#import <sys/file.h>
#import <Carbon/Carbon.h>

static id attribute(id element, NSString *key) {
    CFTypeRef value = NULL;
    if (element) AXUIElementCopyAttributeValue((__bridge AXUIElementRef)element,
                                              (__bridge CFStringRef)key, &value);
    return CFBridgingRelease(value);
}

static id focus(void) {
    id system = CFBridgingRelease(AXUIElementCreateSystemWide());
    return attribute(system, @"AXFocusedUIElement");
}

static NSString *fieldValue(id field) {
    NSString *role = attribute(field, @"AXRole");
    if (![@[@"AXTextArea", @"AXTextField", @"AXComboBox"] containsObject:role] ||
        [attribute(field, @"AXSubrole") isEqual:@"AXSecureTextField"]) return nil;
    id value = attribute(field, @"AXValue");
    return [value isKindOfClass:NSString.class] ? value : nil;
}

// Raycast keeps the mic open even at idle. Its dictation pill is 120x36 points.
static BOOL pill(pid_t pid) {
    if (!pid) return NO;
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly, kCGNullWindowID));
    for (NSDictionary *window in windows) {
        if ([window[@"kCGWindowOwnerPID"] intValue] != pid ||
            [window[@"kCGWindowLayer"] intValue] != 101) continue;
        NSDictionary *bounds = window[@"kCGWindowBounds"];
        if ([bounds[@"Width"] intValue] == 120 && [bounds[@"Height"] intValue] == 36)
            return YES;
    }
    return NO;
}

static void sendKey(CGKeyCode key, CGEventFlags flags) {
    for (int down = 1; down >= 0; --down) {
        CGEventRef event = CGEventCreateKeyboardEvent(NULL, key, down);
        CGEventSetFlags(event, flags);
        CGEventPost(kCGHIDEventTap, event);
        CFRelease(event);
    }
}

// Send the delayed Tab only to the original application. Keep the down
// and up events distinct, even when the pedal helper exits immediately.
static int sendTab(NSRunningApplication *app) {
    CGEventRef down = CGEventCreateKeyboardEvent(NULL, kVK_Tab, true);
    CGEventRef up = CGEventCreateKeyboardEvent(NULL, kVK_Tab, false);
    int result = 1;
    if (down && up && app.isActive && !app.isTerminated) {
        CGEventSetFlags(down, 0);
        CGEventSetFlags(up, 0);
        CGEventPostToPid(app.processIdentifier, down);
        usleep(25000);
        CGEventPostToPid(app.processIdentifier, up);
        result = 0;
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    return result;
}

static CGEventFlags submitFlags(NSString *bundleID) {
    return [bundleID isEqualToString:@"com.openai.codex"] ? kCGEventFlagMaskCommand : 0;
}

static void submit(NSRunningApplication *app, BOOL test) {
    if (!app || ![app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication]) return;
    CGEventFlags flags = submitFlags(app.bundleIdentifier);
    if (test) puts(flags ? "would press Command+Return" : "would press Return");
    else sendKey(kVK_Return, flags);
}

// BTT launches one process per press. Only the first owns the gesture.
// The second atomically renames its pending marker, never posts a key.
static int idleTap(NSRunningApplication *app, BOOL test, const char *pending,
                   const char *twice) {
    int fd = open(pending, O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (fd < 0) return 1;
    close(fd);
    NSTimeInterval end = NSProcessInfo.processInfo.systemUptime + 0.500;
    while (NSProcessInfo.processInfo.systemUptime < end && access(twice, F_OK) != 0)
        usleep(5000);
    // Whichever wins (unlink or rename) decides the key at the deadline.
    BOOL doubleTap = unlink(pending) != 0;
    if (doubleTap && unlink(twice) != 0) return 1;
    if (!app || ![app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication]) return 1;
    if (test) puts(doubleTap ? "would press Return" : "would press Tab");
    else if (doubleTap) sendKey(kVK_Return, 0);
    else return sendTab(app);
    return 0;
}

static int run(BOOL test, BOOL idleTest, const char *pending, const char *twice) {
    pid_t ray = [NSRunningApplication runningApplicationsWithBundleIdentifier:
                 @"com.raycast.macos"].firstObject.processIdentifier;
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (idleTest || !pill(ray)) return idleTap(app, test, pending, twice);

    id field = focus();
    NSString *before = fieldValue(field);
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSInteger initial = board.changeCount;
    if (!pill(ray)) return 1;
    // The existing Dictate hotkey stops the recorder without submitting a draft.
    sendKey(kVK_Return, kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate |
               kCGEventFlagMaskControl | kCGEventFlagMaskShift);
    if (!before || !app) { puts("unreadable field: review manually"); return 1; }

    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 15;
    NSString *candidate = nil;
    while (NSProcessInfo.processInfo.systemUptime < deadline) @autoreleasepool {
        usleep(50000);
        if (![app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication] ||
            ![field isEqual:focus()]) { puts("focus changed"); return 1; }
        NSString *now = fieldValue(field);
        if (!now) return 1;
        BOOL visible = pill(ray);
        BOOL pasted = board.changeCount != initial;
        BOOL changed = ![before isEqual:now] &&
            [now stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length;
        if (test && (pasted || changed || !visible))
            printf("pill=%d clipboard=%d changed=%d\n",visible,pasted,changed);
        if (pasted && changed && !visible) {
            if ([candidate isEqual:now]) {
                submit(app, test);
                return 0;
            }
            candidate = now;
        } else candidate = nil;
    }
    puts("timed out: review manually");
    return 1;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        BOOL idleTest = argc > 1 && strcmp(argv[1], "--test-idle") == 0;
        BOOL test = idleTest || (argc > 1 && strcmp(argv[1], "--test") == 0);
        NSString *base = [NSString stringWithUTF8String:argv[0]];
        if (test) base = [base stringByAppendingString:@".test"];
        const char *pending = [base stringByAppendingString:@".pending"].fileSystemRepresentation;
        const char *twice = [base stringByAppendingString:@".double"].fileSystemRepresentation;
        int fd = open(base.fileSystemRepresentation, O_RDONLY | O_CREAT, 0600);
        if (fd < 0) return 1;
        if (flock(fd, LOCK_EX | LOCK_NB)) {
            if (errno != EWOULDBLOCK) return 1;
            // No pending marker during dictation, so duplicates are ignored.
            return rename(pending, twice) == 0 || errno == ENOENT ? 0 : 1;
        }
        unlink(pending);
        unlink(twice);
        setbuf(stdout, NULL);
        return run(test, idleTest, pending, twice);
    }
}
