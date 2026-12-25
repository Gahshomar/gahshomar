// A second display for the Mac that takes the how-to pictures, with two pixels per point, and makes it the
// main one: the machine's own has one. macOS has no public way to add a display, so this uses the classes
// that Chromium's tests use too (ui/display/mac/test/virtual_display_util_mac.mm). It stays while this runs.
//   clang -fobjc-arc -framework Cocoa mac-retina.m -o mac-retina && ./mac-retina &
#import <Cocoa/Cocoa.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)rate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(nonatomic) unsigned int hiDPI;
@property(nonatomic, strong) NSArray<CGVirtualDisplayMode *> *modes;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(nonatomic) unsigned int vendorID, productID, serialNum, maxPixelsWide, maxPixelsHigh;
@property(nonatomic, strong) NSString *name;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic, strong) dispatch_queue_t queue;
@end
@interface CGVirtualDisplay : NSObject
@property(readonly, nonatomic) unsigned int displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

int main(void) {
    @autoreleasepool {
        Class D = NSClassFromString(@"CGVirtualDisplayDescriptor"), S = NSClassFromString(@"CGVirtualDisplaySettings");
        Class M = NSClassFromString(@"CGVirtualDisplayMode"), V = NSClassFromString(@"CGVirtualDisplay");
        if (!D || !S || !M || !V) { NSLog(@"no virtual displays in this macOS"); return 1; }
        const CGDirectDisplayID own = CGMainDisplayID();
        CGVirtualDisplayDescriptor *d = [[D alloc] init];
        d.queue = dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0);
        d.name = @"How-to";
        d.maxPixelsWide = 3200;
        d.maxPixelsHigh = 1800;
        d.sizeInMillimeters = CGSizeMake(360, 202);
        d.vendorID = 0x1234;
        d.productID = 0x5678;
        d.serialNum = 1;
        CGVirtualDisplay *v = [[V alloc] initWithDescriptor:d];
        CGVirtualDisplaySettings *s = [[S alloc] init];
        s.hiDPI = 1;
        s.modes = @[ [[M alloc] initWithWidth:1600 height:900 refreshRate:60] ];
        if (!v || ![v applySettings:s]) { NSLog(@"the display was refused"); return 1; }
        [NSThread sleepForTimeInterval:3];
        CGDisplayConfigRef c;
        CGBeginDisplayConfiguration(&c);
        CGConfigureDisplayOrigin(c, v.displayID, 0, 0); // the one at 0, 0 is the main one
        CGConfigureDisplayOrigin(c, own, 1600, 0);
        const CGError e = CGCompleteDisplayConfiguration(c, kCGConfigureForSession);
        CGDisplayModeRef m = CGDisplayCopyDisplayMode(v.displayID);
        NSLog(@"display %u, main %u, error %d, %zu x %zu points, %zu x %zu pixels", v.displayID, CGMainDisplayID(), e,
              CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m), CGDisplayModeGetPixelWidth(m), CGDisplayModeGetPixelHeight(m));
        const BOOL sharp = m && CGDisplayModeGetPixelWidth(m) == 2 * CGDisplayModeGetWidth(m);
        if (m) CGDisplayModeRelease(m);
        if (!sharp || CGMainDisplayID() != v.displayID) { NSLog(@"not a sharp main display"); return 1; }
        [[NSRunLoop mainRunLoop] addPort:[NSPort port] forMode:NSDefaultRunLoopMode];
        [[NSRunLoop mainRunLoop] run];
        [v description]; // keeps the display until the end
    }
    return 0;
}
