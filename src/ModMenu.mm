#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <cstdint>
#import "DLS27Offsets.h"

static uintptr_t gBaseAddr = 0;

// Feature toggles
static BOOL gFreezeTime      = NO;
static BOOL gInfStaminaHome  = NO;
static BOOL gDrainStaminaAI  = NO;

static uintptr_t GetMainImageBase() {
    if (gBaseAddr != 0) return gBaseAddr;
    gBaseAddr = (uintptr_t)_dyld_get_image_header(0);
    return gBaseAddr;
}

template <typename T>
static inline T* PtrAt(uint64_t rva) {
    uintptr_t base = GetMainImageBase();
    if (!base || rva == DLS27::UNSET_RVA) return nullptr;
    return reinterpret_cast<T*>(base + rva);
}

static bool IsInActiveMatch() {
    auto* inMatch = PtrAt<uint8_t>(DLS27::RVA_IN_MATCH_FLAG);
    return (inMatch != nullptr && *inMatch != 0);
}

static void TriggerEndHalf() {
    if (!IsInActiveMatch()) return;
    auto* timer    = PtrAt<int32_t>(DLS27::RVA_HALF_TIMER_TICKS);
    auto* stoppage = PtrAt<int32_t>(DLS27::RVA_STOPPAGE_TICKS);
    auto* trigger  = PtrAt<uint8_t>(DLS27::RVA_END_HALF_TRIGGER);
    if (timer && stoppage && trigger) {
        *stoppage = 0;
        *timer    = -1000;
        *trigger  = 1;
    }
}

static void AddHomeGoals(int delta) {
    if (!IsInActiveMatch()) return;
    auto* encHome  = PtrAt<uint8_t>(DLS27::RVA_SCORE_HOME_ENC);
    auto* encAway  = PtrAt<uint8_t>(DLS27::RVA_SCORE_AWAY_ENC);
    auto* xorKey   = PtrAt<uint8_t>(DLS27::RVA_SCORE_XOR_KEY);
    auto* checksum = PtrAt<uint8_t>(DLS27::RVA_SCORE_CHECKSUM);
    auto* seedA    = PtrAt<uint8_t>(DLS27::RVA_CHECKSUM_SEED_A);
    auto* seedB    = PtrAt<uint8_t>(DLS27::RVA_CHECKSUM_SEED_B);
    if (!encHome || !encAway || !xorKey || !checksum || !seedA || !seedB) return;

    uint8_t key  = *xorKey;
    uint8_t home = (*encHome) ^ key;
    uint8_t away = (*encAway) ^ key;

    int newHome = (int)home + delta;
    if (newHome > 99) newHome = 99;
    home = (uint8_t)newHome;

    *encHome  = home ^ key;
    *checksum = (*seedA) ^ (uint8_t)(home + away) ^ (*seedB);
}

static void ApplyTickMods() {
    if (!IsInActiveMatch()) return;

    if (gFreezeTime) {
        auto* subTick = PtrAt<int32_t>(DLS27::RVA_SUBTICK_ACCUM);
        if (subTick) *subTick = 0;
    }

    if (gInfStaminaHome || gDrainStaminaAI) {
        auto* players = PtrAt<uintptr_t>(DLS27::RVA_PLAYER_PTR_ARRAY);
        if (players) {
            for (int i = 0; i < 22; i++) {
                uintptr_t p = players[i];
                if (p < 0x100000000ULL) continue; // sanity check
                int32_t* stamina = reinterpret_cast<int32_t*>(p + DLS27::OFF_PLAYER_STAMINA);
                if (i < 11 && gInfStaminaHome) {
                    *stamina = DLS27::STAMINA_MAX;
                } else if (i >= 11 && gDrainStaminaAI) {
                    *stamina = DLS27::STAMINA_MIN;
                }
            }
        }
    }
}

@interface DLS27ModOverlay : NSObject
@property (nonatomic, strong) UIButton *toggleBtn;
@property (nonatomic, strong) UIView   *panelView;
@property (nonatomic, strong) NSTimer  *tickTimer;
@end

@implementation DLS27ModOverlay

+ (instancetype)shared {
    static DLS27ModOverlay *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [DLS27ModOverlay new]; });
    return inst;
}

- (UIWindow *)activeWindow {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive &&
            [scene isKindOfClass:[UIWindowScene class]]) {
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w.isKeyWindow) return w;
            }
        }
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (void)setupUI {
    UIWindow *win = [self activeWindow];
    if (!win) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self setupUI]; });
        return;
    }

    // Floating button
    self.toggleBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.toggleBtn.frame = CGRectMake(20, 100, 48, 48);
    self.toggleBtn.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.75];
    self.toggleBtn.layer.cornerRadius = 24;
    self.toggleBtn.layer.borderWidth = 1.5;
    self.toggleBtn.layer.borderColor = [UIColor systemGreenColor].CGColor;
    [self.toggleBtn setTitle:@"MOD" forState:UIControlStateNormal];
    self.toggleBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [self.toggleBtn addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDrag:)];
    [self.toggleBtn addGestureRecognizer:pan];
    [win addSubview:self.toggleBtn];

    // Menu panel
    self.panelView = [[UIView alloc] initWithFrame:CGRectMake(80, 90, 260, 290)];
    self.panelView.backgroundColor = [[UIColor colorWithRed:0.08 green:0.09 blue:0.12 alpha:0.92] copy];
    self.panelView.layer.cornerRadius = 12;
    self.panelView.layer.borderWidth = 1;
    self.panelView.layer.borderColor = [UIColor systemGreenColor].CGColor;
    self.panelView.hidden = YES;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 10, 236, 24)];
    title.text = @"DLS 2027 Mod (20261201)";
    title.textColor = [UIColor systemGreenColor];
    title.font = [UIFont boldSystemFontOfSize:14];
    title.textAlignment = NSTextAlignmentCenter;
    [self.panelView addSubview:title];

    CGFloat y = 44;
    y = [self addSwitch:@"Đóng băng thời gian" y:y tag:1];
    y = [self addSwitch:@"Vô hạn thể lực (Nhà)" y:y tag:2];
    y = [self addSwitch:@"Cạn thể lực (Khách)" y:y tag:3];

    [self addActionButton:@"Kết thúc hiệp ngay" y:y + 6 action:@selector(onEndHalf)];
    [self addActionButton:@"+1 Bàn thắng (Đội nhà)" y:y + 46 action:@selector(onAdd1Goal)];
    [self addActionButton:@"+5 Bàn thắng (Đội nhà)" y:y + 86 action:@selector(onAdd5Goals)];

    [win addSubview:self.panelView];

    self.tickTimer = [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer * _Nonnull timer) {
        ApplyTickMods();
    }];
}

- (CGFloat)addSwitch:(NSString *)label y:(CGFloat)y tag:(NSInteger)tag {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 170, 30)];
    lbl.text = label;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont systemFontOfSize:13];
    [self.panelView addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(196, y, 0, 0)];
    sw.tag = tag;
    sw.transform = CGAffineTransformMakeScale(0.8, 0.8);
    [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [self.panelView addSubview:sw];
    return y + 36;
}

- (void)addActionButton:(NSString *)title y:(CGFloat)y action:(SEL)sel {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(14, y, 232, 32);
    btn.backgroundColor = [UIColor colorWithRed:0.15 green:0.35 blue:0.22 alpha:1.0];
    btn.layer.cornerRadius = 6;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [self.panelView addSubview:btn];
}

- (void)toggleMenu { self.panelView.hidden = !self.panelView.hidden; }

- (void)handleDrag:(UIPanGestureRecognizer *)pan {
    CGPoint p = [pan translationInView:self.toggleBtn.superview];
    self.toggleBtn.center = CGPointMake(self.toggleBtn.center.x + p.x, self.toggleBtn.center.y + p.y);
    [pan setTranslation:CGPointZero inView:self.toggleBtn.superview];
}

- (void)onSwitchChanged:(UISwitch *)sw {
    if (sw.tag == 1) gFreezeTime     = sw.isOn;
    if (sw.tag == 2) gInfStaminaHome = sw.isOn;
    if (sw.tag == 3) gDrainStaminaAI = sw.isOn;
}

- (void)onEndHalf   { TriggerEndHalf(); }
- (void)onAdd1Goal  { AddHomeGoals(1); }
- (void)onAdd5Goals { AddHomeGoals(5); }

@end

__attribute__((constructor))
static void DLS27ModInit() {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[DLS27ModOverlay shared] setupUI];
    });
}
