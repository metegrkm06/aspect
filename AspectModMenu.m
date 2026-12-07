#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSString *const kModProKey = @"AspectMod_ProEnabled";
static NSString *const kModGoldKey = @"AspectMod_CustomGold";
static NSString *const kModAdminKey = @"AspectMod_AdminEnabled";

static UIButton *gFloatBtn = nil;
static UIView *gMenuView = nil;
static UITextField *gGoldField = nil;
static UILabel *gProStatusLabel = nil;

static BOOL isProEnabled(void) {
    if ([[NSUserDefaults standardUserDefaults] objectForKey:kModProKey] == nil) {
        return YES; // enabled by default
    }
    return [[NSUserDefaults standardUserDefaults] boolForKey:kModProKey];
}

static NSInteger customGoldAmount(void) {
    if ([[NSUserDefaults standardUserDefaults] objectForKey:kModGoldKey] == nil) {
        return 999999; // default
    }
    return [[NSUserDefaults standardUserDefaults] integerForKey:kModGoldKey];
}

// Recursively rewrite JSON dictionary/array responses for gold & pro fields
static id rewriteJSONObject(id obj) {
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *dict = [obj mutableCopy];
        NSInteger gold = customGoldAmount();
        BOOL pro = isProEnabled();

        for (NSString *key in [dict allKeys]) {
            id val = dict[key];
            if (pro && ([key isEqualToString:@"subscription"] ||
                        [key isEqualToString:@"currentSubscription"] ||
                        [key isEqualToString:@"subscriptionTier"] ||
                        [key isEqualToString:@"tier"])) {
                dict[key] = @"pro";
            } else if (pro && ([key isEqualToString:@"isPro"] ||
                               [key isEqualToString:@"hasPro"] ||
                               [key isEqualToString:@"isSubscribed"])) {
                dict[key] = @YES;
            } else if ([key isEqualToString:@"gold"] ||
                       [key isEqualToString:@"goldBalance"] ||
                       [key isEqualToString:@"balance"]) {
                if ([val isKindOfClass:[NSNumber class]]) {
                    dict[key] = @(gold);
                } else {
                    dict[key] = rewriteJSONObject(val);
                }
            } else if ([key isEqualToString:@"adminPrivileges"] ||
                       [key isEqualToString:@"isAdmin"] ||
                       [key isEqualToString:@"adminAccess"]) {
                dict[key] = @YES;
            } else {
                dict[key] = rewriteJSONObject(val);
            }
        }
        return dict;
    } else if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *arr = [NSMutableArray arrayWithCapacity:[obj count]];
        for (id item in obj) {
            [arr addObject:rewriteJSONObject(item)];
        }
        return arr;
    }
    return obj;
}

// Swizzle NSJSONSerialization +JSONObjectWithData:options:error:
static id (*orig_JSONObjectWithData)(id, SEL, NSData *, NSJSONReadingOptions, NSError **);
static id hooked_JSONObjectWithData(id self, SEL _cmd, NSData *data, NSJSONReadingOptions opt, NSError **error) {
    id res = orig_JSONObjectWithData(self, _cmd, data, opt, error);
    if (res) {
        return rewriteJSONObject(res);
    }
    return res;
}

@interface AspectModController : NSObject
+ (instancetype)shared;
- (void)toggleMenu;
- (void)handlePan:(UIPanGestureRecognizer *)pan;
- (void)applyGold;
- (void)givePro;
@end

@implementation AspectModController

+ (instancetype)shared {
    static AspectModController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[AspectModController alloc] init];
    });
    return inst;
}

- (UIWindow *)keyWindow {
    for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *w in scene.windows) {
                if (w.isKeyWindow) return w;
            }
            if (scene.windows.count > 0) return scene.windows.firstObject;
        }
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (void)setupUI {
    UIWindow *win = [self keyWindow];
    if (!win || gFloatBtn) return;

    gFloatBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    gFloatBtn.frame = CGRectMake(20, 120, 56, 36);
    gFloatBtn.backgroundColor = [UIColor colorWithRed:0.45 green:0.25 blue:0.95 alpha:0.92];
    gFloatBtn.layer.cornerRadius = 18;
    gFloatBtn.layer.borderWidth = 1.5;
    gFloatBtn.layer.borderColor = [UIColor whiteColor].CGColor;
    [gFloatBtn setTitle:@"MOD" forState:UIControlStateNormal];
    gFloatBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [gFloatBtn addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [gFloatBtn addGestureRecognizer:pan];
    [win addSubview:gFloatBtn];

    gMenuView = [[UIView alloc] initWithFrame:CGRectMake(30, 170, 270, 230)];
    gMenuView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.95];
    gMenuView.layer.cornerRadius = 16;
    gMenuView.layer.borderWidth = 1.5;
    gMenuView.layer.borderColor = [UIColor colorWithRed:0.45 green:0.25 blue:0.95 alpha:1.0].CGColor;
    gMenuView.hidden = YES;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, 238, 24)];
    title.text = @"Aspect Mod Menu";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:16];
    [gMenuView addSubview:title];

    gGoldField = [[UITextField alloc] initWithFrame:CGRectMake(16, 48, 150, 36)];
    gGoldField.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1.0];
    gGoldField.textColor = [UIColor whiteColor];
    gGoldField.layer.cornerRadius = 8;
    gGoldField.keyboardType = UIKeyboardTypeNumberPad;
    gGoldField.text = [NSString stringWithFormat:@"%ld", (long)customGoldAmount()];
    gGoldField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 36)];
    gGoldField.leftViewMode = UITextFieldViewModeAlways;
    [gMenuView addSubview:gGoldField];

    UIButton *goldBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    goldBtn.frame = CGRectMake(174, 48, 80, 36);
    goldBtn.backgroundColor = [UIColor colorWithRed:0.95 green:0.72 blue:0.15 alpha:1.0];
    goldBtn.layer.cornerRadius = 8;
    [goldBtn setTitle:@"Set Gold" forState:UIControlStateNormal];
    [goldBtn setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    goldBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [goldBtn addTarget:self action:@selector(applyGold) forControlEvents:UIControlEventTouchUpInside];
    [gMenuView addSubview:goldBtn];

    UIButton *proBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    proBtn.frame = CGRectMake(16, 100, 238, 40);
    proBtn.backgroundColor = [UIColor colorWithRed:0.45 green:0.25 blue:0.95 alpha:1.0];
    proBtn.layer.cornerRadius = 10;
    [proBtn setTitle:@"Give Pro (Active)" forState:UIControlStateNormal];
    [proBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    proBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [proBtn addTarget:self action:@selector(givePro) forControlEvents:UIControlEventTouchUpInside];
    [gMenuView addSubview:proBtn];

    gProStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 150, 238, 60)];
    gProStatusLabel.numberOfLines = 3;
    gProStatusLabel.textColor = [UIColor lightGrayColor];
    gProStatusLabel.font = [UIFont systemFontOfSize:12];
    gProStatusLabel.text = [NSString stringWithFormat:@"Pro: %@ | Gold: %ld\nAdmin: ON", isProEnabled() ? @"ON" : @"OFF", (long)customGoldAmount()];
    [gMenuView addSubview:gProStatusLabel];

    [win addSubview:gMenuView];
}

- (void)toggleMenu {
    gMenuView.hidden = !gMenuView.hidden;
    [gGoldField resignFirstResponder];
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    UIView *superview = gFloatBtn.superview;
    CGPoint translation = [pan translationInView:superview];
    gFloatBtn.center = CGPointMake(gFloatBtn.center.x + translation.x, gFloatBtn.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:superview];
}

- (void)applyGold {
    NSInteger val = [gGoldField.text integerValue];
    [[NSUserDefaults standardUserDefaults] setInteger:val forKey:kModGoldKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [gGoldField resignFirstResponder];
    gProStatusLabel.text = [NSString stringWithFormat:@"Pro: %@ | Gold: %ld\nAdmin: ON (Reload screen)", isProEnabled() ? @"ON" : @"OFF", (long)val];
}

- (void)givePro {
    BOOL next = !isProEnabled();
    [[NSUserDefaults standardUserDefaults] setBool:next forKey:kModProKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    gProStatusLabel.text = [NSString stringWithFormat:@"Pro: %@ | Gold: %ld\nAdmin: ON (Reload screen)", next ? @"ON" : @"OFF", (long)customGoldAmount()];
}

@end

__attribute__((constructor))
static void AspectModInit(void) {
    Method m = class_getClassMethod([NSJSONSerialization class], @selector(JSONObjectWithData:options:error:));
    if (m) {
        orig_JSONObjectWithData = (id (*)(id, SEL, NSData *, NSJSONReadingOptions, NSError **))method_getImplementation(m);
        method_setImplementation(m, (IMP)hooked_JSONObjectWithData);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[AspectModController shared] setupUI];
    });
}
