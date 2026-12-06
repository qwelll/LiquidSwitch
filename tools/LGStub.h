// LGStub.h — 离线编译用的最小 iOS SDK 头文件子集
// 仅用于在 Linux 上交叉编译本 tweak，不参与真机运行。
#pragma once

// 不用系统 math.h，改用编译器内建，避免 iOS target 找不到 glibc 头
#ifndef fabs
#define fabs(x) __builtin_fabs(x)
#endif

// ---------------- 基础类型 ----------------
typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#ifndef nil
#define nil ((id)0)
#endif
#ifndef NULL
#define NULL ((void *)0)
#endif
#ifndef MAX
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#endif
#ifndef MIN
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#endif

typedef double CGFloat;
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef double CFTimeInterval;
typedef long long int64_t;
typedef unsigned int uint32_t;

typedef struct CGPoint { CGFloat x; CGFloat y; } CGPoint;
typedef struct CGSize { CGFloat width; CGFloat height; } CGSize;
typedef struct CGRect { CGPoint origin; CGSize size; } CGRect;
typedef struct CGAffineTransform { CGFloat a, b, c, d; CGFloat tx, ty; } CGAffineTransform;

typedef struct CGColor *CGColorRef;
typedef struct CGPath *CGPathRef;

typedef struct objc_method *Method;

#define NS_ASSUME_NONNULL_BEGIN
#define NS_ASSUME_NONNULL_END
#ifndef CF_RETURNS_RETAINED
#define CF_RETURNS_RETAINED __attribute__((cf_returns_retained))
#endif
#ifndef __unused
#define __unused __attribute__((unused))
#endif
#define NS_ENUM(_type, _name) _type _name; enum
#define NS_OPTIONS(_type, _name) _type _name; enum

// ---------------- CoreGraphics 内联函数 ----------------
static inline CGPoint CGPointMake(CGFloat x, CGFloat y) { CGPoint p; p.x = x; p.y = y; return p; }
static inline CGSize CGSizeMake(CGFloat width, CGFloat height) { CGSize s; s.width = width; s.height = height; return s; }
static inline CGRect CGRectMake(CGFloat x, CGFloat y, CGFloat width, CGFloat height) {
    CGRect r; r.origin.x = x; r.origin.y = y; r.size.width = width; r.size.height = height; return r;
}
static inline CGFloat CGRectGetWidth(CGRect r) { return r.size.width; }
static inline CGFloat CGRectGetHeight(CGRect r) { return r.size.height; }
static inline CGFloat CGRectGetMinX(CGRect r) { return r.origin.x; }
static inline CGFloat CGRectGetMinY(CGRect r) { return r.origin.y; }
static inline CGFloat CGRectGetMidX(CGRect r) { return r.origin.x + r.size.width / 2.0; }
static inline CGFloat CGRectGetMidY(CGRect r) { return r.origin.y + r.size.height / 2.0; }
static inline CGFloat CGRectGetMaxX(CGRect r) { return r.origin.x + r.size.width; }
static inline CGFloat CGRectGetMaxY(CGRect r) { return r.origin.y + r.size.height; }
static inline CGRect CGRectInset(CGRect r, CGFloat dx, CGFloat dy) {
    return CGRectMake(r.origin.x + dx, r.origin.y + dy, r.size.width - 2.0 * dx, r.size.height - 2.0 * dy);
}
static inline BOOL CGRectEqualToRect(CGRect a, CGRect b) {
    return (a.origin.x == b.origin.x && a.origin.y == b.origin.y &&
            a.size.width == b.size.width && a.size.height == b.size.height);
}
static inline BOOL CGRectContainsPoint(CGRect r, CGPoint p) {
    return (p.x >= r.origin.x && p.x <= r.origin.x + r.size.width &&
            p.y >= r.origin.y && p.y <= r.origin.y + r.size.height);
}
static inline CGAffineTransform CGAffineTransformMakeScale(CGFloat sx, CGFloat sy) {
    CGAffineTransform t = { sx, 0, 0, sy, 0, 0 }; return t;
}
static const CGAffineTransform CGAffineTransformIdentity = { 1, 0, 0, 1, 0, 0 };
static const CGRect CGRectZero = { { 0, 0 }, { 0, 0 } };
static const CGSize CGSizeZero = { 0, 0 };

// ---------------- objc runtime ----------------
typedef enum {
    OBJC_ASSOCIATION_ASSIGN = 0,
    OBJC_ASSOCIATION_RETAIN_NONATOMIC = 1,
    OBJC_ASSOCIATION_COPY_NONATOMIC = 3,
    OBJC_ASSOCIATION_RETAIN = 01401,
    OBJC_ASSOCIATION_COPY = 01403
} objc_AssociationPolicy;

Class objc_getClass(const char *name);
id objc_getAssociatedObject(id object, const void *key);
void objc_setAssociatedObject(id object, const void *key, id value, objc_AssociationPolicy policy);
Method class_getInstanceMethod(Class cls, SEL name);
void method_exchangeImplementations(Method m1, Method m2);
typedef id (*IMP)(id, SEL, ...);
Method *class_copyMethodList(Class cls, unsigned int *outCount);
SEL method_getName(Method m);
IMP method_getImplementation(Method m);
const char *method_getTypeEncoding(Method m);
BOOL class_addMethod(Class cls, SEL name, IMP imp, const char *types);

// ---------------- dispatch ----------------
typedef unsigned long long dispatch_time_t;
typedef long dispatch_once_t;
#define DISPATCH_TIME_NOW 0ull
#define NSEC_PER_SEC 1000000000ull
void dispatch_once(dispatch_once_t *predicate, void (^block)(void));
dispatch_time_t dispatch_time(dispatch_time_t when, long long delta);
void dispatch_after(dispatch_time_t when, void *queue, void (^block)(void));
void *dispatch_get_main_queue(void);

// ---------------- Foundation ----------------
@class NSString, NSArray, NSDictionary, NSNumber, NSBundle;

@protocol NSObject
@end

__attribute__((objc_root_class))
@interface NSObject <NSObject>
+ (instancetype)alloc;
+ (instancetype)new;
- (instancetype)init;
+ (Class)class;
- (Class)class;
- (BOOL)isKindOfClass:(Class)aClass;
- (BOOL)respondsToSelector:(SEL)aSelector;
- (BOOL)isEqual:(id)object;
- (NSUInteger)hash;
- (NSString *)description;
@end

@interface NSString : NSObject
@property (nonatomic, readonly) NSUInteger length;
@property (nonatomic, readonly) const char *UTF8String;
- (BOOL)isEqualToString:(NSString *)other;
- (BOOL)containsString:(NSString *)other;
- (BOOL)hasPrefix:(NSString *)prefix;
+ (instancetype)stringWithUTF8String:(const char *)str;
+ (instancetype)stringWithFormat:(NSString *)format, ...;
@end

typedef struct {
    unsigned long state;
    __unsafe_unretained id *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
} NSFastEnumerationState;

@interface NSArray<__covariant ObjectType> : NSObject
+ (instancetype)array;
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly, nullable) ObjectType firstObject;
@property (nonatomic, readonly, nullable) ObjectType lastObject;
- (ObjectType)objectAtIndexedSubscript:(NSUInteger)index;
+ (instancetype)arrayWithObjects:(const id [])objects count:(NSUInteger)cnt;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(__unsafe_unretained id *)buffer
                                    count:(NSUInteger)len;
@end

@interface NSNumber : NSObject
+ (NSNumber *)numberWithDouble:(double)value;
+ (NSNumber *)numberWithFloat:(float)value;
+ (NSNumber *)numberWithInt:(int)value;
+ (NSNumber *)numberWithBool:(BOOL)value;
@property (nonatomic, readonly) double doubleValue;
@property (nonatomic, readonly) BOOL boolValue;
@end

@interface NSDictionary<__covariant KeyType, __covariant ObjectType> : NSObject
@end

@interface NSBundle : NSObject
+ (NSBundle *)mainBundle;
@property (nonatomic, readonly, nullable) NSString *bundleIdentifier;
@end

@interface NSException : NSObject
@end

typedef NSUInteger NSKeyValueObservingOptions;
enum {
    NSKeyValueObservingOptionNew = 0x01,
    NSKeyValueObservingOptionOld = 0x02,
    NSKeyValueObservingOptionInitial = 0x04,
    NSKeyValueObservingOptionPrior = 0x08
};

typedef NSString *NSKeyValueChangeKey;

@interface NSObject (LGKVO)
- (void)addObserver:(NSObject *)observer
         forKeyPath:(NSString *)keyPath
            options:(NSKeyValueObservingOptions)options
            context:(nullable void *)context;
- (void)removeObserver:(NSObject *)observer forKeyPath:(NSString *)keyPath;
- (void)observeValueForKeyPath:(nullable NSString *)keyPath
                      ofObject:(nullable id)object
                        change:(nullable NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(nullable void *)context;
@end

Class NSClassFromString(NSString *aClassName);
NSString *NSStringFromClass(Class aClass);

// ---------------- QuartzCore ----------------
typedef NSString *CACornerCurve;
static const CACornerCurve kCACornerCurveCircular = @"circular";
static const CACornerCurve kCACornerCurveContinuous = @"continuous";

@class CAAnimation;

@interface CALayer : NSObject
+ (instancetype)layer;
@property (nonatomic) CGRect frame;
@property (nonatomic) CGRect bounds;
@property (nonatomic) CGPoint position;
@property (nonatomic) CGFloat cornerRadius;
@property (nonatomic) CACornerCurve cornerCurve;
@property (nonatomic) BOOL masksToBounds;
@property (nonatomic, getter=isOpaque) BOOL opaque;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic, nullable) CGColorRef backgroundColor;
@property (nonatomic, nullable) CGColorRef shadowColor;
@property (nonatomic) float shadowOpacity;
@property (nonatomic) CGFloat shadowRadius;
@property (nonatomic) CGSize shadowOffset;
- (void)addSublayer:(CALayer *)layer;
- (void)addAnimation:(CAAnimation *)anim forKey:(nullable NSString *)key;
@end

@interface CAAnimation : NSObject
+ (instancetype)animation;
@end

@interface CAMediaTimingFunction : NSObject
+ (instancetype)functionWithName:(NSString *)name;
@end

static NSString *const kCAMediaTimingFunctionEaseInEaseOut = @"easeInEaseOut";

@interface CABasicAnimation : CAAnimation
+ (instancetype)animationWithKeyPath:(nullable NSString *)path;
@property (nonatomic, strong, nullable) id fromValue;
@property (nonatomic, strong, nullable) id toValue;
@property (nonatomic) CFTimeInterval duration;
@property (nonatomic, strong, nullable) CAMediaTimingFunction *timingFunction;
@end

@interface CAGradientLayer : CALayer
@property (nonatomic, copy, nullable) NSArray *colors;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *locations;
@property (nonatomic) CGPoint startPoint;
@property (nonatomic) CGPoint endPoint;
@end

@interface CAShapeLayer : CALayer
@property (nonatomic, nullable) CGPathRef path;
@property (nonatomic, nullable) CGColorRef fillColor;
@property (nonatomic, nullable) CGColorRef strokeColor;
@property (nonatomic) CGFloat lineWidth;
@end

// ---------------- UIKit ----------------
@class UIWindow, UIEvent, UIGestureRecognizer, UIVisualEffect, UIColor;

typedef NSUInteger UIViewAutoresizing;
enum {
    UIViewAutoresizingNone = 0,
    UIViewAutoresizingFlexibleLeftMargin = 1 << 0,
    UIViewAutoresizingFlexibleWidth = 1 << 1,
    UIViewAutoresizingFlexibleRightMargin = 1 << 2,
    UIViewAutoresizingFlexibleTopMargin = 1 << 3,
    UIViewAutoresizingFlexibleHeight = 1 << 4,
    UIViewAutoresizingFlexibleBottomMargin = 1 << 5
};

typedef NSUInteger UIViewAnimationOptions;
enum {
    UIViewAnimationOptionLayoutSubviews = 1 << 0,
    UIViewAnimationOptionAllowUserInteraction = 1 << 1,
    UIViewAnimationOptionBeginFromCurrentState = 1 << 2,
    UIViewAnimationOptionRepeat = 1 << 3,
    UIViewAnimationOptionCurveEaseInOut = 0 << 16,
    UIViewAnimationOptionCurveEaseIn = 1 << 16,
    UIViewAnimationOptionCurveEaseOut = 2 << 16,
    UIViewAnimationOptionCurveLinear = 3 << 16
};

@interface UIView : NSObject
- (instancetype)initWithFrame:(CGRect)frame;
@property (nonatomic) CGRect frame;
@property (nonatomic) CGRect bounds;
@property (nonatomic) CGPoint center;
@property (nonatomic) CGAffineTransform transform;
@property (nonatomic) CGFloat alpha;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic, getter=isOpaque) BOOL opaque;
@property (nonatomic, getter=isUserInteractionEnabled) BOOL userInteractionEnabled;
@property (nonatomic) BOOL clipsToBounds;
@property (nonatomic, strong, nullable) UIColor *backgroundColor;
@property (nonatomic) UIViewAutoresizing autoresizingMask;
@property (nonatomic, readonly) CALayer *layer;
@property (nonatomic, readonly, copy) NSArray<UIView *> *subviews;
@property (nonatomic, readonly, nullable) UIView *superview;
@property (nonatomic, readonly, nullable) UIWindow *window;
@property (nonatomic, copy, nullable) NSString *accessibilityIdentifier;
@property (nonatomic) BOOL isAccessibilityElement;
- (void)addSubview:(UIView *)view;
- (void)bringSubviewToFront:(UIView *)view;
- (void)setNeedsLayout;
- (void)layoutIfNeeded;
- (void)layoutSubviews;
- (BOOL)pointInside:(CGPoint)point withEvent:(nullable UIEvent *)event;
- (void)addGestureRecognizer:(UIGestureRecognizer *)gestureRecognizer;
+ (void)animateWithDuration:(NSTimeInterval)duration
                      delay:(NSTimeInterval)delay
                    options:(UIViewAnimationOptions)options
                 animations:(void (^)(void))animations
                 completion:(nullable void (^)(BOOL finished))completion;
+ (void)animateWithDuration:(NSTimeInterval)duration
                      delay:(NSTimeInterval)delay
     usingSpringWithDamping:(CGFloat)dampingRatio
      initialSpringVelocity:(CGFloat)velocity
                    options:(UIViewAnimationOptions)options
                 animations:(void (^)(void))animations
                 completion:(nullable void (^)(BOOL finished))completion;
@end

@interface UIWindow : UIView
@end

@interface UIEvent : NSObject
@end

@interface UIColor : NSObject
+ (UIColor *)clearColor;
+ (UIColor *)whiteColor;
+ (UIColor *)blackColor;
+ (UIColor *)systemGreenColor;
+ (UIColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
+ (UIColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha;
@property (nonatomic, readonly) CGColorRef CGColor;
@end

typedef NSUInteger UIControlEvents;
enum {
    UIControlEventTouchDown = 1 << 0,
    UIControlEventTouchDownRepeat = 1 << 1,
    UIControlEventTouchDragInside = 1 << 2,
    UIControlEventTouchDragOutside = 1 << 3,
    UIControlEventTouchDragEnter = 1 << 4,
    UIControlEventTouchDragExit = 1 << 5,
    UIControlEventTouchUpInside = 1 << 6,
    UIControlEventTouchUpOutside = 1 << 7,
    UIControlEventTouchCancel = 1 << 8,
    UIControlEventValueChanged = 1 << 12,
    UIControlEventPrimaryActionTriggered = 1 << 13,
    UIControlEventEditingDidBegin = 1 << 16,
    UIControlEventEditingChanged = 1 << 17,
    UIControlEventEditingDidEnd = 1 << 18,
    UIControlEventEditingDidEndOnExit = 1 << 19,
    UIControlEventAllTouchEvents = 0x00000FFF,
    UIControlEventAllEditingEvents = 0x000F0000,
    UIControlEventApplicationReserved = 0x0F000000,
    UIControlEventSystemReserved = 0xF0000000,
    UIControlEventAllEvents = 0xFFFFFFFF
};

@interface UIControl : UIView
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, getter=isHighlighted) BOOL highlighted;
- (void)sendActionsForControlEvents:(UIControlEvents)controlEvents;
@end

@interface UISwitch : UIControl
@property (nonatomic, getter=isOn) BOOL on;
@property (nonatomic, strong, nullable) UIColor *onTintColor;
@property (nonatomic, strong, nullable) UIColor *thumbTintColor;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

typedef NSInteger UIBlurEffectStyle;
enum {
    UIBlurEffectStyleExtraLight = 0,
    UIBlurEffectStyleLight = 1,
    UIBlurEffectStyleDark = 2,
    UIBlurEffectStyleExtraDark = 3,
    UIBlurEffectStyleRegular = 4,
    UIBlurEffectStyleProminent = 5,
    UIBlurEffectStyleSystemUltraThinMaterial = 6,
    UIBlurEffectStyleSystemThinMaterial = 7,
    UIBlurEffectStyleSystemMaterial = 8,
    UIBlurEffectStyleSystemThickMaterial = 9,
    UIBlurEffectStyleSystemChromeMaterial = 10,
    UIBlurEffectStyleSystemUltraThinMaterialLight = 11,
    UIBlurEffectStyleSystemThinMaterialLight = 12,
    UIBlurEffectStyleSystemMaterialLight = 13,
    UIBlurEffectStyleSystemThickMaterialLight = 14,
    UIBlurEffectStyleSystemChromeMaterialLight = 15,
    UIBlurEffectStyleSystemUltraThinMaterialDark = 16,
    UIBlurEffectStyleSystemThinMaterialDark = 17,
    UIBlurEffectStyleSystemMaterialDark = 18,
    UIBlurEffectStyleSystemThickMaterialDark = 19,
    UIBlurEffectStyleSystemChromeMaterialDark = 20
};

@interface UIVisualEffect : NSObject
@end

@interface UIBlurEffect : UIVisualEffect
+ (UIBlurEffect *)effectWithStyle:(UIBlurEffectStyle)style;
@end

@interface UIVisualEffectView : UIView
- (instancetype)initWithEffect:(nullable UIVisualEffect *)effect;
@property (nonatomic, readonly, strong) UIView *contentView;
@end

typedef NSInteger UIGestureRecognizerState;
enum {
    UIGestureRecognizerStatePossible = 0,
    UIGestureRecognizerStateBegan = 1,
    UIGestureRecognizerStateChanged = 2,
    UIGestureRecognizerStateEnded = 3,
    UIGestureRecognizerStateCancelled = 4,
    UIGestureRecognizerStateFailed = 5,
    UIGestureRecognizerStateRecognized = UIGestureRecognizerStateEnded
};

@class UIGestureRecognizer;

@protocol UIGestureRecognizerDelegate
@optional
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer;
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer;
@end

@interface UIGestureRecognizer : NSObject
- (instancetype)initWithTarget:(nullable id)target action:(nullable SEL)action;
@property (nonatomic, weak, nullable) id delegate;
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic) BOOL cancelsTouchesInView;
@property (nonatomic, readonly) UIGestureRecognizerState state;
@end

@interface UIPanGestureRecognizer : UIGestureRecognizer
- (CGPoint)translationInView:(nullable UIView *)view;
- (CGPoint)velocityInView:(nullable UIView *)view;
@end

@interface UITapGestureRecognizer : UIGestureRecognizer
@end

typedef NSInteger UIImpactFeedbackStyle;
enum {
    UIImpactFeedbackStyleLight = 0,
    UIImpactFeedbackStyleMedium = 1,
    UIImpactFeedbackStyleHeavy = 2,
    UIImpactFeedbackStyleSoft = 3,
    UIImpactFeedbackStyleRigid = 4
};

@interface UIFeedbackGenerator : NSObject
- (void)prepare;
@end

@interface UIImpactFeedbackGenerator : UIFeedbackGenerator
- (instancetype)initWithStyle:(UIImpactFeedbackStyle)style;
- (void)impactOccurred;
@end

@interface UISelectionFeedbackGenerator : UIFeedbackGenerator
- (void)selectionChanged;
@end

@interface UIBezierPath : NSObject
+ (instancetype)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)cornerRadius;
@property (nonatomic, readonly) CGPathRef CGPath;
@end

// ============================================================
// 标准版新增：Foundation 扩展
// ============================================================

@class NSError;
@class NSRunLoop;

@interface NSError : NSObject
@end

@interface NSObject (LGCopy)
- (id)copy;
@end

@interface NSLock : NSObject
- (void)lock;
- (void)unlock;
@end

@interface NSMutableArray<ObjectType> : NSArray<ObjectType>
+ (instancetype)arrayWithCapacity:(NSUInteger)capacity;
- (void)addObject:(ObjectType)object;
- (void)removeAllObjects;
@end

@interface NSHashTable<ObjectType> : NSObject
+ (instancetype)weakObjectsHashTable;
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly, copy) NSArray<ObjectType> *allObjects;
- (void)addObject:(ObjectType)object;
- (void)removeObject:(ObjectType)object;
@end

@interface NSSet<__covariant ObjectType> : NSObject
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly, nullable) ObjectType anyObject;
@end

static NSString *const NSRunLoopCommonModes = @"kCFRunLoopCommonModes";

@interface NSRunLoop : NSObject
+ (NSRunLoop *)mainRunLoop;
@end

void NSLog(NSString *format, ...);

// ============================================================
// 标准版新增：dispatch 补充
// ============================================================
void dispatch_async(void *queue, void (^block)(void));
void *dispatch_get_global_queue(long identifier, unsigned long flags);

// ============================================================
// 标准版新增：CoreGraphics 位图与图像
// ============================================================
typedef struct CGContext *CGContextRef;
typedef struct CGColorSpace *CGColorSpaceRef;
typedef struct CGImage *CGImageRef;
typedef unsigned long size_t;

#define kCGImageAlphaPremultipliedLast 1
#define kCGBitmapByteOrder32Big (4 << 12)
#define kCGInterpolationMedium 4

CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void);
void CGColorSpaceRelease(CGColorSpaceRef space);
CGContextRef CGBitmapContextCreate(void *data, size_t width, size_t height,
                                   size_t bitsPerComponent, size_t bytesPerRow,
                                   CGColorSpaceRef space, uint32_t bitmapInfo);
void CGContextRelease(CGContextRef context);
void CGContextTranslateCTM(CGContextRef context, CGFloat tx, CGFloat ty);
void CGContextScaleCTM(CGContextRef context, CGFloat sx, CGFloat sy);
void CGContextSetInterpolationQuality(CGContextRef context, int quality);
void CGContextDrawImage(CGContextRef context, CGRect rect, CGImageRef image);
size_t CGImageGetWidth(CGImageRef image);
size_t CGImageGetHeight(CGImageRef image);
CGImageRef CGImageRetain(CGImageRef image);
void CGImageRelease(CGImageRef image);

void *memset(void *dst, int c, size_t n);
void *calloc(size_t count, size_t size);
void free(void *ptr);

static inline BOOL CGSizeEqualToSize(CGSize a, CGSize b) {
    return (a.width == b.width && a.height == b.height);
}

// ============================================================
// 标准版新增：QuartzCore 补充
// ============================================================
CFTimeInterval CACurrentMediaTime(void);

@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void)setDisableActions:(BOOL)flag;
@end

@interface CADisplayLink : NSObject
+ (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)selector;
- (void)addToRunLoop:(NSRunLoop *)runloop forMode:(NSString *)mode;
- (void)invalidate;
@property (nonatomic, readonly) CFTimeInterval timestamp;
@end

// ============================================================
// 标准版新增：UIKit 补充
// ============================================================
@class UIScreen, UITouch, UIImage;

@interface UIScreen : NSObject
@property (nonatomic, readonly) CGFloat scale;
@end

@interface UIWindow (LGScreen)
@property (nonatomic, readonly, nullable) UIScreen *screen;
@end

@interface UITouch : NSObject
@property (nonatomic, readonly) CFTimeInterval timestamp;
- (CGPoint)locationInView:(nullable UIView *)view;
@end

@interface UIView (LGTouch)
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(nullable UIEvent *)event;
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(nullable UIEvent *)event;
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(nullable UIEvent *)event;
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(nullable UIEvent *)event;
- (CGRect)convertRect:(CGRect)rect toView:(nullable UIView *)view;
- (BOOL)drawViewHierarchyInRect:(CGRect)rect afterScreenUpdates:(BOOL)afterUpdates;
@end

@interface UIColor (LGRGB)
- (BOOL)getRed:(nullable CGFloat *)red
         green:(nullable CGFloat *)green
          blue:(nullable CGFloat *)blue
         alpha:(nullable CGFloat *)alpha;
@end

@interface UIImage : NSObject
@property (nonatomic, readonly, nullable) CGImageRef CGImage;
@end

typedef NSInteger UIGraphicsImageRendererFormatRange;
enum {
    UIGraphicsImageRendererFormatRangeUnspecified = -1,
    UIGraphicsImageRendererFormatRangeAutomatic = 0,
    UIGraphicsImageRendererFormatRangeExtended = 1,
    UIGraphicsImageRendererFormatRangeStandard = 2
};

@interface UIGraphicsImageRendererFormat : NSObject
+ (instancetype)defaultFormat;
@property (nonatomic) CGFloat scale;
@property (nonatomic, getter=isOpaque) BOOL opaque;
@property (nonatomic) UIGraphicsImageRendererFormatRange preferredRange;
@end

@interface UIGraphicsImageRendererContext : NSObject
@property (nonatomic, readonly) CGContextRef CGContext;
@end

@interface UIGraphicsImageRenderer : NSObject
- (instancetype)initWithSize:(CGSize)size format:(UIGraphicsImageRendererFormat *)format;
- (UIImage *)imageWithActions:(void (^)(UIGraphicsImageRendererContext *context))actions;
@end

@interface UIScrollView : UIView
@property (nonatomic) CGPoint contentOffset;
@end

typedef NSInteger UIUserInterfaceStyle;
enum {
    UIUserInterfaceStyleUnspecified = 0,
    UIUserInterfaceStyleLight = 1,
    UIUserInterfaceStyleDark = 2
};

@interface UITraitCollection : NSObject
@property (nonatomic, readonly) UIUserInterfaceStyle userInterfaceStyle;
@end

@interface UIView (LGTrait)
@property (nonatomic, readonly) UITraitCollection *traitCollection;
- (void)traitCollectionDidChange:(nullable UITraitCollection *)previousTraitCollection;
@end

// ============================================================
// 标准版新增：dlopen（真机由 <dlfcn.h> 提供）
// ============================================================
#define RTLD_LAZY 0x1
#define RTLD_GLOBAL 0x100
void *dlopen(const char *path, int mode);
