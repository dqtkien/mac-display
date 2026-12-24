#import "CGVirtualDisplayBridge.h"
#import <dispatch/dispatch.h>

@protocol MDCGVirtualDisplayDescriptorProtocol <NSObject>
@property (nonatomic, assign) uint32_t vendorID;
@property (nonatomic, assign) uint32_t productID;
@property (nonatomic, assign) uint32_t serialNumber;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CGSize sizeInMillimeters;
@property (nonatomic, assign) uint32_t maxPixelsWide;
@property (nonatomic, assign) uint32_t maxPixelsHigh;
@property (nonatomic, assign) CGPoint redPrimary;
@property (nonatomic, assign) CGPoint greenPrimary;
@property (nonatomic, assign) CGPoint bluePrimary;
@property (nonatomic, assign) CGPoint whitePoint;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, copy, nullable) void (^terminationHandler)(id, id);
@end

@protocol MDCGVirtualDisplayModeProtocol <NSObject>
- (instancetype)initWithWidth:(uint32_t)width
                       height:(uint32_t)height
                  refreshRate:(double)refreshRate;
@end

@protocol MDCGVirtualDisplaySettingsProtocol <NSObject>
@property (nonatomic, assign) uint32_t hiDPI;
@property (nonatomic, copy) NSArray *modes;
@end

@protocol MDCGVirtualDisplayProtocol <NSObject>
@property (nonatomic, readonly) CGDirectDisplayID displayID;
- (nullable instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

static NSString * const MDVirtualDisplayErrorDomain = @"com.macdisplay.virtualdisplay";

@implementation MDVirtualDisplayConfig

- (instancetype)init {
    self = [super init];
    if (self) {
        _name = @"MacDisplay Virtual";
        _vendorID = 0x1E6D;
        _productID = 0x5B11;
        _serialNumber = 1;
        _logicalWidth = 2048;
        _logicalHeight = 1152;
        _hiDPI = YES;
        _refreshRate = 60.0;
        _ppi = 110.0;
    }
    return self;
}

@end

@interface MDVirtualDisplayHandle ()
@property (nonatomic, strong, nullable) id<MDCGVirtualDisplayProtocol> displayObject;
@property (nonatomic, assign, readwrite) CGDirectDisplayID displayID;
@end

@implementation MDVirtualDisplayHandle

+ (BOOL)isSupported {
    return NSClassFromString(@"CGVirtualDisplayDescriptor") != nil
        && NSClassFromString(@"CGVirtualDisplayMode") != nil
        && NSClassFromString(@"CGVirtualDisplaySettings") != nil
        && NSClassFromString(@"CGVirtualDisplay") != nil;
}

- (nullable instancetype)initWithConfig:(MDVirtualDisplayConfig *)config
                                  error:(NSError * _Nullable * _Nullable)error {
    self = [super init];
    if (!self) {
        return nil;
    }

    Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
    Class displayClass = NSClassFromString(@"CGVirtualDisplay");

    if (!descriptorClass || !modeClass || !settingsClass || !displayClass) {
        if (error) {
            *error = [NSError errorWithDomain:MDVirtualDisplayErrorDomain
                                         code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"CGVirtualDisplay classes are unavailable on this macOS version."}];
        }
        return nil;
    }

    uint32_t logicalWidth = MIN(MAX(config.logicalWidth, 640u), 7680u);
    uint32_t logicalHeight = MIN(MAX(config.logicalHeight, 480u), 4320u);
    uint32_t backingWidth = config.hiDPI ? (logicalWidth * 2u) : logicalWidth;
    uint32_t backingHeight = config.hiDPI ? (logicalHeight * 2u) : logicalHeight;
    double ppi = config.ppi > 10.0 ? config.ppi : 110.0;
    double refreshRate = config.refreshRate > 1.0 ? MIN(MAX(config.refreshRate, 30.0), 240.0) : 60.0;

    // Physical size derived from logical dimensions and PPI (25.4 mm per inch).
    double widthMM = ((double)logicalWidth / ppi) * 25.4;
    double heightMM = ((double)logicalHeight / ppi) * 25.4;

    id<MDCGVirtualDisplayDescriptorProtocol> descriptor = [[descriptorClass alloc] init];
    descriptor.name = config.name.length > 0 ? config.name : @"MacDisplay Virtual";
    descriptor.vendorID = config.vendorID;
    descriptor.productID = config.productID;
    descriptor.serialNumber = config.serialNumber;
    descriptor.maxPixelsWide = backingWidth;
    descriptor.maxPixelsHigh = backingHeight;
    descriptor.sizeInMillimeters = CGSizeMake(widthMM, heightMM);
    // Standard sRGB chromaticity primaries & D65 white point.
    descriptor.redPrimary = CGPointMake(0.6400, 0.3300);
    descriptor.greenPrimary = CGPointMake(0.3000, 0.6000);
    descriptor.bluePrimary = CGPointMake(0.1500, 0.0600);
    descriptor.whitePoint = CGPointMake(0.3127, 0.3290);
    descriptor.queue = dispatch_get_main_queue();

    __weak typeof(self) weakSelf = self;
    descriptor.terminationHandler = ^(id disp, id info) {
        (void)disp;
        (void)info;
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) {
            strongSelf.displayObject = nil;
            strongSelf.displayID = kCGNullDirectDisplay;
        }
    };

    id<MDCGVirtualDisplayProtocol> display = [[displayClass alloc] initWithDescriptor:descriptor];
    if (!display) {
        if (error) {
            *error = [NSError errorWithDomain:MDVirtualDisplayErrorDomain
                                         code:2
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to initialize CGVirtualDisplay."}];
        }
        return nil;
    }

    id<MDCGVirtualDisplaySettingsProtocol> settings = [[settingsClass alloc] init];
    settings.hiDPI = config.hiDPI ? 1 : 0;

    NSMutableArray *modes = [NSMutableArray array];
    id<MDCGVirtualDisplayModeProtocol> logicalMode = [[modeClass alloc] initWithWidth:logicalWidth
                                                                               height:logicalHeight
                                                                          refreshRate:refreshRate];
    if (logicalMode) {
        [modes addObject:logicalMode];
    }
    if (config.hiDPI) {
        id<MDCGVirtualDisplayModeProtocol> backingMode = [[modeClass alloc] initWithWidth:backingWidth
                                                                                   height:backingHeight
                                                                              refreshRate:refreshRate];
        if (backingMode) {
            [modes addObject:backingMode];
        }
    }
    settings.modes = modes;

    if (![display applySettings:settings]) {
        if (error) {
            *error = [NSError errorWithDomain:MDVirtualDisplayErrorDomain
                                         code:3
                                     userInfo:@{NSLocalizedDescriptionKey: @"Failed to apply CGVirtualDisplay settings."}];
        }
        return nil;
    }

    _displayObject = display;
    _displayID = display.displayID;
    return self;
}

- (BOOL)isValid {
    return self.displayObject != nil && self.displayID != kCGNullDirectDisplay;
}

- (void)invalidate {
    self.displayObject = nil;
    self.displayID = kCGNullDirectDisplay;
}

- (void)dealloc {
    _displayObject = nil;
    _displayID = kCGNullDirectDisplay;
}

@end
