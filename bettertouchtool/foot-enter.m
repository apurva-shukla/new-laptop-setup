// BTT launches this on a device-scoped B press. No resident keyboard monitor.
#import <Cocoa/Cocoa.h>
#import <sys/file.h>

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

static void sendReturn(CGEventFlags flags) {
    for (int down = 1; down >= 0; --down) {
        CGEventRef event = CGEventCreateKeyboardEvent(NULL, 36, down);
        CGEventSetFlags(event, flags);
        CGEventPost(kCGHIDEventTap, event);
        CFRelease(event);
    }
}

static CGEventFlags submitFlags(NSString *bundleID) {
    return [bundleID isEqualToString:@"com.openai.codex"] ? kCGEventFlagMaskCommand : 0;
}

static void submit(NSRunningApplication *app, BOOL test) {
    if (!app || ![app isEqual:NSWorkspace.sharedWorkspace.frontmostApplication]) return;
    CGEventFlags flags = submitFlags(app.bundleIdentifier);
    if (test) puts(flags ? "would press Command+Return" : "would press Return");
    else sendReturn(flags);
}

static int run(BOOL test) {
    pid_t ray = [NSRunningApplication runningApplicationsWithBundleIdentifier:
                 @"com.raycast.macos"].firstObject.processIdentifier;
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!pill(ray)) {
        submit(app, test);
        return 0;
    }

    id field = focus();
    NSString *before = fieldValue(field);
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSInteger initial = board.changeCount;
    if (!pill(ray)) return 1;
    // The existing Dictate hotkey stops the recorder without submitting a draft.
    sendReturn(kCGEventFlagMaskCommand | kCGEventFlagMaskAlternate |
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
        // Ignore duplicate B presses until the first request finishes.
        int fd = open(argv[0], O_RDONLY);
        if (fd < 0 || flock(fd, LOCK_EX | LOCK_NB)) return 1;
        setbuf(stdout, NULL);
        return run(argc > 1 && strcmp(argv[1], "--test") == 0);
    }
}
