// Sends one or two fingers' touches to a booted iOS simulator through the channel Simulator.app uses for the mouse
// (SimulatorKit's HID client), each finger on its own timeline. Xcode's device interaction tools start every finger
// of a gesture at the same moment, so a second finger that taps while a first one is held needs this.
// Build: clang -fobjc-arc -framework Foundation -framework CoreGraphics touch_injector.m -o touch_injector
// Usage: touch_injector <simulator udid> <screen width> <screen height> <finger>=<path>...
// <finger> is 1 or 2. A path is `<seconds>:<x>,<y>` points joined by spaces, in screen points: the finger goes down
// at the first, moves in straight lines and lifts at the last. A finger may have several paths, one after another;
// finger 2 touches only while finger 1 does. Prints the system uptime, in seconds, at which second 0 of the paths fell.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <mach/mach_time.h>
#import <objc/message.h>
#import <objc/runtime.h>

typedef struct { double time; CGPoint point; } PathPoint;
typedef struct { PathPoint *points; int count; } FingerPath;

// NSEventType values the message builder tells a press, a lift and a move by.
enum { mouseDown = 1, mouseUp = 2, mouseDragged = 6 };
enum { touchTarget = 0x32 };
// Where a two-finger message keeps the second finger: what it does (3 down or up, 4 move) and whether it touches.
enum { messageChunkCount = 0x1c, secondFingerChange = 0x178, secondFingerTouchesA = 0x1a4, secondFingerTouchesB = 0x1a8 };
enum { changeTouchState = 3, changeMove = 4 };

static void fail(NSString *message) {
    fprintf(stderr, "%s\n", message.UTF8String);
    exit(1);
}

static FingerPath parsePath(const char *text) {
    NSArray<NSString *> *parts = [[NSString stringWithUTF8String:text] componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    FingerPath path = { calloc(parts.count, sizeof(PathPoint)), 0 };
    for (NSString *part in parts) {
        if (part.length == 0) continue;
        double time, x, y;
        if (sscanf(part.UTF8String, "%lf:%lf,%lf", &time, &x, &y) != 3) fail([NSString stringWithFormat:@"bad path point '%@'", part]);
        path.points[path.count++] = (PathPoint){ time, CGPointMake(x, y) };
    }
    if (path.count < 2) fail(@"a path needs at least two points");
    return path;
}

static BOOL touches(FingerPath path, double time) {
    return time >= path.points[0].time && time < path.points[path.count - 1].time;
}

static CGPoint position(FingerPath path, double time) {
    for (int i = 1; i < path.count; i++) {
        PathPoint from = path.points[i - 1], to = path.points[i];
        if (time > to.time) continue;
        double progress = to.time > from.time ? MAX(0, time - from.time) / (to.time - from.time) : 1;
        return CGPointMake(from.point.x + (to.point.x - from.point.x) * progress, from.point.y + (to.point.y - from.point.y) * progress);
    }
    return path.points[path.count - 1].point;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 5) fail(@"usage: touch_injector <simulator udid> <screen width> <screen height> <finger>=<path>...");
        NSString *udid = [NSString stringWithUTF8String:argv[1]];
        CGSize screen = CGSizeMake(atof(argv[2]), atof(argv[3]));
        FingerPath *paths[2] = { calloc(argc, sizeof(FingerPath)), calloc(argc, sizeof(FingerPath)) };
        int pathCounts[2] = { 0, 0 };
        double end = 0, begin = INFINITY;
        for (int i = 4; i < argc; i++) {
            int finger = argv[i][0] - '1';
            if ((finger != 0 && finger != 1) || argv[i][1] != '=') fail([NSString stringWithFormat:@"bad path '%s': it starts with 1= or 2=", argv[i]]);
            FingerPath path = parsePath(argv[i] + 2);
            paths[finger][pathCounts[finger]++] = path;
            if (finger == 0) {
                begin = MIN(begin, path.points[0].time);
                end = MAX(end, path.points[path.count - 1].time);
            }
        }
        if (pathCounts[0] == 0) fail(@"finger 1 needs a path");

        NSString *developerDirectory = [NSProcessInfo.processInfo.environment[@"DEVELOPER_DIR"] ?: @"/Applications/Xcode.app/Contents/Developer" copy];
        if (!dlopen("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator", RTLD_NOW)) fail(@"cannot load CoreSimulator");
        NSString *simulatorKit = [developerDirectory stringByAppendingPathComponent:@"../SharedFrameworks/SimulatorKit.framework/SimulatorKit"];
        void *kit = dlopen(simulatorKit.fileSystemRepresentation, RTLD_NOW);
        if (!kit) fail([NSString stringWithFormat:@"cannot load SimulatorKit: %s", dlerror()]);
        void *(*messageForMouse)(CGPoint *, CGPoint *, uint32_t, NSUInteger, CGSize, NSUInteger) = dlsym(kit, "IndigoHIDMessageForMouseNSEvent");
        if (!messageForMouse) fail(@"SimulatorKit has no IndigoHIDMessageForMouseNSEvent");

        NSError *error = nil;
        id context = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(NSClassFromString(@"SimServiceContext"),
            NSSelectorFromString(@"sharedServiceContextForDeveloperDir:error:"), developerDirectory, &error);
        id deviceSet = ((id (*)(id, SEL, NSError **))objc_msgSend)(context, NSSelectorFromString(@"defaultDeviceSetWithError:"), &error);
        NSDictionary *devices = ((id (*)(id, SEL))objc_msgSend)(deviceSet, NSSelectorFromString(@"devicesByUDID"));
        id device = devices[[[NSUUID alloc] initWithUUIDString:udid]];
        if (!device) fail([NSString stringWithFormat:@"no simulator %@: %@", udid, error]);
        Class clientClass = NSClassFromString(@"SimulatorKit.SimDeviceLegacyHIDClient");
        id client = ((id (*)(id, SEL, id, NSError **))objc_msgSend)([clientClass alloc], NSSelectorFromString(@"initWithDevice:error:"), device, &error);
        if (!client) fail([NSString stringWithFormat:@"no HID client: %@", error]);
        SEL send = NSSelectorFromString(@"sendWithMessage:freeWhenDone:completionQueue:completion:");
        if (![client respondsToSelector:send]) fail(@"the HID client cannot send messages");

        mach_timebase_info_data_t timebase;
        mach_timebase_info(&timebase);
        uint64_t start = mach_absolute_time() + (uint64_t)(0.05 * 1e9) * timebase.denom / timebase.numer;
        printf("%.3f\n", (double)start * timebase.numer / timebase.denom / 1e9);
        fflush(stdout);
        BOOL touched[2] = { NO, NO };
        CGPoint points[2] = { CGPointZero, CGPointZero };
        // The builder drops a move that follows another within 16 ms.
        for (double tick = begin; ; tick += 0.02) {
            double time = MIN(tick, end);
            mach_wait_until(start + (uint64_t)(time * 1e9) * timebase.denom / timebase.numer);
            BOOL touchesNow[2] = { NO, NO };
            for (int finger = 0; finger < 2; finger++) {
                for (int i = 0; i < pathCounts[finger]; i++) {
                    if (!touches(paths[finger][i], time)) continue;
                    touchesNow[finger] = YES;
                    points[finger] = position(paths[finger][i], time);
                }
            }
            touchesNow[1] = touchesNow[1] && touchesNow[0];
            if (touchesNow[0] || touched[0]) {
                NSUInteger type = touchesNow[0] == touched[0] ? mouseDragged : touchesNow[0] ? mouseDown : mouseUp;
                BOOL carriesSecond = touchesNow[1] || touched[1];
                uint8_t *message = messageForMouse(&points[0], carriesSecond ? &points[1] : NULL, touchTarget, type, screen, 0);
                if (message) {
                    if (carriesSecond) {
                        *(uint32_t *)(message + secondFingerChange) = touchesNow[1] == touched[1] ? changeMove : changeTouchState;
                        *(uint32_t *)(message + secondFingerTouchesA) = touchesNow[1];
                        *(uint32_t *)(message + secondFingerTouchesB) = touchesNow[1];
                    } else if (message[messageChunkCount] == 3) {
                        message[messageChunkCount] = 2;
                    }
                    ((void (*)(id, SEL, void *, BOOL, id, id))objc_msgSend)(client, send, message, YES, nil, nil);
                    touched[0] = touchesNow[0];
                    touched[1] = touchesNow[1];
                }
            }
            if (time >= end) break;
        }
        [NSThread sleepForTimeInterval:0.2];
    }
    return 0;
}
