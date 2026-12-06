//
//  LGSwitchGlassView.h
//  LiquidSwitch 标准版 —— 液态玻璃开关视图
//
//  这是一个 UIControl 子类，覆盖在原生 UISwitch 上方并完全接管触摸。
//  视觉由 Metal 实时渲染（SDF 圆角 + 折射 + 色散 + 菲涅尔 + 阴影），
//  交互（点击 / 拖动 / 弹簧回弹 / 触感）全部自行实现。
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface LGSwitchGlassView : UIControl

@property (nonatomic, weak, readonly, nullable) UISwitch *hostSwitch;

/// 绑定宿主 UISwitch。玻璃层会自动同步其尺寸、状态与颜色。
- (instancetype)initWithHostSwitch:(UISwitch *)hostSwitch;

/// 宿主或外部状态变化时调用，同步并播放动画
- (void)syncFromHostAnimated:(BOOL)animated;

/// 尺寸或位置变化时调用，重算几何与背景快照
- (void)layoutGlass;

/// 滚动等场景下批量刷新所有存活实例（内部有节流）
+ (void)refreshAllGlassViews;

@end

NS_ASSUME_NONNULL_END
