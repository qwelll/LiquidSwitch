#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 覆盖在 UISwitch 上的液态玻璃层。
/// 只负责视觉与交互，状态始终回写到宿主 UISwitch。
@interface LGSwitchGlassView : UIControl

@property (nonatomic, weak, readonly, nullable) UISwitch *hostSwitch;

- (instancetype)initWithHostSwitch:(UISwitch *)hostSwitch;

/// 从宿主开关同步视觉状态（on/off、enabled、onTintColor）。
- (void)syncFromHostAnimated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
