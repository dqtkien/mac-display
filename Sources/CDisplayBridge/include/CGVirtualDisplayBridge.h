#ifndef CGVirtualDisplayBridge_h
#define CGVirtualDisplayBridge_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface MDVirtualDisplayConfig : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) uint32_t vendorID;
@property (nonatomic, assign) uint32_t productID;
@property (nonatomic, assign) uint32_t serialNumber;
@property (nonatomic, assign) uint32_t logicalWidth;
@property (nonatomic, assign) uint32_t logicalHeight;
@property (nonatomic, assign) BOOL hiDPI;
@property (nonatomic, assign) double refreshRate;
@property (nonatomic, assign) double ppi;

@end

@interface MDVirtualDisplayHandle : NSObject

@property (nonatomic, readonly) CGDirectDisplayID displayID;
@property (nonatomic, readonly, getter=isValid) BOOL valid;

+ (BOOL)isSupported;

- (nullable instancetype)initWithConfig:(MDVirtualDisplayConfig *)config
                                  error:(NSError * _Nullable * _Nullable)error;
- (void)invalidate;

@end

NS_ASSUME_NONNULL_END

#endif /* CGVirtualDisplayBridge_h */
