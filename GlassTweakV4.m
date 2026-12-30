#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <dlfcn.h>
#import "FeedPolicy.h"

@protocol GGAuth <NSObject>
- (BOOL)canEvaluatePolicy:(NSInteger)policy error:(NSError **)error;
- (void)evaluatePolicy:(NSInteger)policy localizedReason:(NSString *)reason reply:(void (^)(BOOL, NSError *))reply;
@end
static id<GGAuth> Auth(void) {
    if (!NSBundle.mainBundle.infoDictionary[@"NSFaceIDUsageDescription"]) return nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dlopen("/System/Library/Frameworks/LocalAuthentication.framework/LocalAuthentication", RTLD_LAZY | RTLD_LOCAL); });
    return (id<GGAuth>)[NSClassFromString(@"LAContext") new];
}
static UIVisualEffect *GlassEffect(void) {
    Class c=NSClassFromString(@"UIGlassEffect");
    if(c && [c isSubclassOfClass:UIVisualEffect.class]) {
        UIVisualEffect *effect=[c new];
        if(effect)return effect;
    }
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
}
static UIColor *Accent(void) { return [UIColor colorWithRed:.32 green:.96 blue:.75 alpha:1]; }
static NSString *const P = @"gg.glass.v4.";
static NSUserDefaults *D(void) { return NSUserDefaults.standardUserDefaults; }
static NSString *K(NSString *s) { return [P stringByAppendingString:s]; }
static BOOL Flag(NSString *s) { return [D() boolForKey:K(s)]; }
static NSInteger Num(NSString *s) { return [D() integerForKey:K(s)]; }
static void SetNum(NSString *s, NSInteger n) { [D() setInteger:n forKey:K(s)]; }
static NSString *Norm(NSString *s) { return [[(s ?: @"") lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }
static UIWindow *Window(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive || ![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows)
            if (w.isKeyWindow && !w.hidden) return w;
    }
    for(UIWindow *w in UIApplication.sharedApplication.windows)if(w.isKeyWindow&&!w.hidden&&w.rootViewController)return w;
    return nil;
}
static UIViewController *Top(UIViewController *v) {
    while (v) {
        if (v.presentedViewController) { v=v.presentedViewController; continue; }
        if ([v isKindOfClass:UINavigationController.class]) {
            UIViewController *n=((UINavigationController *)v).visibleViewController;
            if (n && n!=v) {v=n; continue;}
        }
        if ([v isKindOfClass:UITabBarController.class]) {
            UIViewController *n=((UITabBarController *)v).selectedViewController;
            if (n && n!=v) {v=n; continue;}
        }
        return v;
    }
    return nil;
}
static BOOL Visible(UIView *v, UIWindow *w) {
    if (!v.window || v.window != w || v.hidden || v.alpha < .05 || CGRectIsEmpty(v.bounds)) return NO;
    for (UIView *p=v.superview;p;p=p.superview) if (p.hidden || p.alpha < .05) return NO;
    return CGRectIntersectsRect([v convertRect:v.bounds toView:w], w.bounds);
}
static void Walk(UIView *v, NSMutableArray<UIView *> *out) {
    if (!v || out.count>=3500) return;
    [out addObject:v];
    for (UIView *c in v.subviews) Walk(c,out);
}
static NSArray<UIView *> *Views(UIView *root) {
    NSMutableArray *a=[NSMutableArray array]; Walk(root,a); return a;
}
static NSString *Mark(UIView *v) {
    if (v.accessibilityLabel.length) return Norm(v.accessibilityLabel);
    if ([v isKindOfClass:UILabel.class]) return Norm(((UILabel *)v).text);
    return @"";
}
static NSArray<NSNumber *> *Rates(void) { return @[@0,@0.5,@0.75,@1,@1.25,@1.5,@2]; }
static float Speed(void) { NSInteger i=Num(@"speed"); return i>=0 && i<(NSInteger)Rates().count ? Rates()[i].floatValue : 0; }
static NSHashTable<AVPlayer *> *players;
static NSMapTable<AVPlayerItem *, NSArray<NSNumber *> *> *qualityOriginal;
static void Remember(AVPlayer *p) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!players) players=[NSHashTable weakObjectsHashTable];
        [players addObject:p];
    });
}
static void (*OrigSetRate)(AVPlayer *,SEL,float);
static void PatchedRate(AVPlayer *p,SEL sel,float x) {
    float s=Speed(); Remember(p);
    OrigSetRate(p,sel,(x>0 && s>0) ? s : x);
}
static void (*OrigPlay)(AVPlayer *,SEL);
static void PatchedPlay(AVPlayer *p,SEL sel) {
    Remember(p); OrigPlay(p,sel);
    float s=Speed();
    if (s>0 && p.rate>0 && OrigSetRate) OrigSetRate(p,@selector(setRate:),s);
}
static void HookPlayer(void) {
    Method m=class_getInstanceMethod(AVPlayer.class,@selector(setRate:));
    if(m){OrigSetRate=(void (*)(AVPlayer *,SEL,float))method_getImplementation(m);method_setImplementation(m,(IMP)PatchedRate);}
    m=class_getInstanceMethod(AVPlayer.class,@selector(play));
    if(m){OrigPlay=(void (*)(AVPlayer *,SEL))method_getImplementation(m); method_setImplementation(m,(IMP)PatchedPlay);}
}

// Targets verified against Objective-C metadata in TikTok 48.3.0 (build 483034).
static __weak UIViewController *nativeFeed, *nativeSettings, *nativeComments;
static __weak id nativePlayer;
static BOOL nativeHooks;
static BOOL IsClass(id o, NSString *n) {Class c=NSClassFromString(n);return c && [o isKindOfClass:c];}
static id GetObj(id o, NSString *n) {
    SEL sel=NSSelectorFromString(n);Method m=o?class_getInstanceMethod(object_getClass(o),sel):NULL;
    if(!m||method_getNumberOfArguments(m)!=2)return nil;
    char t[32]={0};method_getReturnType(m,t,sizeof t);if(t[0]!='@')return nil;
    return ((id(*)(id,SEL))objc_msgSend)(o,sel);
}
static BOOL GetBool(id o,NSString *n, BOOL fallback){
    SEL sel=NSSelectorFromString(n);Method m=o?class_getInstanceMethod(object_getClass(o),sel):NULL;
    if(!m||method_getNumberOfArguments(m)!=2)return fallback;
    char t[32]={0};method_getReturnType(m,t,sizeof t);if(t[0]!='B'&&t[0]!='c')return fallback;
    return ((BOOL(*)(id,SEL))objc_msgSend)(o,sel);
}
static BOOL CallVoid(id o,NSString *n){
    SEL sel=NSSelectorFromString(n);Method m=o?class_getInstanceMethod(object_getClass(o),sel):NULL;
    if(!m || method_getNumberOfArguments(m)!=2)return NO;
    char t[16]={0};method_getReturnType(m,t,sizeof t);if(t[0]!='v')return NO;
    ((void(*)(id,SEL))objc_msgSend)(o,sel);return YES;
}
static IMP Replace(Class c, SEL sel, IMP replacement, unsigned args, char ret, char arg){
    if(!c)return NULL;
    Method m=class_getInstanceMethod(c,sel);if(!m||method_getNumberOfArguments(m)!=args)return NULL;
    char type[32]={0};method_getReturnType(m,type,sizeof type);if(type[0]!=ret)return NULL;
    if(args==3){method_getArgumentType(m,2,type,sizeof type);if(type[0]!=arg)return NULL;}
    IMP old=method_getImplementation(m);const char *enc=method_getTypeEncoding(m);
    if(!class_addMethod(c,sel,replacement,enc))class_replaceMethod(c,sel,replacement,enc);
    return old;
}
static void (*SettingsAppear)(id,SEL,BOOL),(*SettingsDisappear)(id,SEL,BOOL),(*FeedAppear)(id,SEL,BOOL),(*FeedDisappear)(id,SEL,BOOL),(*CommentAppear)(id,SEL,BOOL),(*CommentDisappear)(id,SEL,BOOL);
static void SAppear(id o,SEL s,BOOL a){SettingsAppear(o,s,a);nativeSettings=o;}
static void SDisappear(id o,SEL s,BOOL a){SettingsDisappear(o,s,a);if(nativeSettings==o)nativeSettings=nil;}
static void FAppear(id o,SEL s,BOOL a){FeedAppear(o,s,a);nativeFeed=o;}
static void FDisappear(id o,SEL s,BOOL a){FeedDisappear(o,s,a);if(nativeFeed==o)nativeFeed=nil;}
static void CAppear(id o,SEL s,BOOL a){CommentAppear(o,s,a);nativeComments=o;}
static void CDisappear(id o,SEL s,BOOL a){CommentDisappear(o,s,a);if(nativeComments==o)nativeComments=nil;}
static void (*PlayerRate)(id,SEL,double),(*LegacyRate)(id,SEL,float);
static BOOL (*PlayerPlay)(id,SEL);
static void NewRate(id o,SEL s,double x){nativePlayer=o;double speed=Speed();PlayerRate(o,s,(x>0&&speed>0)?speed:x);}
static void OldRate(id o,SEL s,float x){float speed=Speed();LegacyRate(o,s,(x>0&&speed>0)?speed:x);}
static BOOL NewPlay(id o,SEL s){BOOL ok=PlayerPlay(o,s);nativePlayer=o;double speed=Speed();if(ok&&speed>0&&PlayerRate)PlayerRate(o,@selector(setPlaybackRate:),speed);return ok;}
static void InstallNative(void){
    if(nativeHooks)return;
    Class st=NSClassFromString(@"TTKSettingsViewController"),fd=NSClassFromString(@"AWENewFeedTableViewController"),pl=NSClassFromString(@"TTKMediaVideoPlayerController");
    if(!st||!fd||!pl)return;
    nativeHooks=YES;
    SEL appear=@selector(viewDidAppear:),disappear=@selector(viewDidDisappear:);
    SettingsAppear=(void*)Replace(st,appear,(IMP)SAppear,3,'v','B');
    SettingsDisappear=(void*)Replace(st,disappear,(IMP)SDisappear,3,'v','B');
    FeedAppear=(void*)Replace(fd,appear,(IMP)FAppear,3,'v','B');
    FeedDisappear=(void*)Replace(fd,disappear,(IMP)FDisappear,3,'v','B');
    Class co=NSClassFromString(@"TTKCommentPanelViewController");
    CommentAppear=(void*)Replace(co,appear,(IMP)CAppear,3,'v','B');
    CommentDisappear=(void*)Replace(co,disappear,(IMP)CDisappear,3,'v','B');
    PlayerRate=(void*)Replace(pl,@selector(setPlaybackRate:),(IMP)NewRate,3,'v','d');
    PlayerPlay=(void*)Replace(pl,@selector(play),(IMP)NewPlay,2,'B',0);
    LegacyRate=(void*)Replace(NSClassFromString(@"AWEVideoPlayerController"),@selector(setPlaybackRate:),(IMP)OldRate,3,'v','f');
}
static UIViewController *FindVC(UIWindow *w,NSString *name){
    for(UIView *v in Views(w)){
        if(!Visible(v,w))continue;
        UIResponder *r=v.nextResponder;
        if(IsClass(r,name)&&[r isKindOfClass:UIViewController.class])return (UIViewController*)r;
    }return nil;
}
@interface GGController : NSObject
@property(nonatomic,strong) UIButton *entry;
@property(nonatomic,weak) UIScrollView *settingsScroll;
@property(nonatomic) UIEdgeInsets originalInset;
@property(nonatomic,strong) NSMapTable<UIView *,NSDictionary *> *styled;
@property(nonatomic,strong) UIView *lockScreen;
@property(nonatomic) BOOL needsUnlock;
@property(nonatomic) BOOL authenticating;
@property(nonatomic) NSUInteger tickCount;
@property(nonatomic,copy) NSString *nativeID;
@property(nonatomic) NSTimeInterval lastSkip;
@property(nonatomic,strong) UIView *panel;
@property(nonatomic,strong) UIStackView *settings;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic,strong) NSMapTable<UIView *,NSNumber *> *hiddenViews;
@property(nonatomic,weak) UIScrollView *feed;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic) CGFloat lastOffset;
@property(nonatomic) NSTimeInterval lastChange;
@property(nonatomic) NSUInteger skipped;
@property(nonatomic,copy) NSString *feedState;
@property(nonatomic) BOOL moving;
@end

@implementation GGController
- (instancetype)init {
    if((self=[super init])){
        _hiddenViews=[NSMapTable weakToStrongObjectsMapTable];
        _styled=[NSMapTable weakToStrongObjectsMapTable];
        _needsUnlock=Flag(@"lock");
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(backgrounded) name:UIApplicationDidEnterBackgroundNotification object:nil];
        _lastOffset=-CGFLOAT_MAX; _feedState=@"Лента не выбрана";
        _timer=[NSTimer timerWithTimeInterval:0.65 target:self selector:@selector(tick) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    }return self;
}
- (void)restoreUI {
    for(UIView *v in self.hiddenViews.keyEnumerator) v.hidden=[[self.hiddenViews objectForKey:v] boolValue];
    [self.hiddenViews removeAllObjects];
}
- (void)backgrounded {
    if(Flag(@"lock")) self.needsUnlock=YES;
    [self closePanel];
}
- (void)removeEntry {
    if(self.settingsScroll) self.settingsScroll.contentInset=self.originalInset;
    [self.entry removeFromSuperview];self.entry=nil;self.settingsScroll=nil;
}
- (BOOL)settingsVisible:(UIWindow *)w {
    if(nativeSettings && nativeSettings.isViewLoaded && Visible(nativeSettings.view,w))return YES;
    if((nativeSettings=FindVC(w,@"TTKSettingsViewController")))return YES;
    NSSet *names=[NSSet setWithArray:@[@"settings and privacy",@"settings & privacy",@"настройки и конфиденциальность",@"настройки и приватность",@"баптаулар және құпиялылық"]];
    for(UIView *v in Views(w)) {
        if(!Visible(v,w) || ![names containsObject:Mark(v)])continue;
        CGRect r=[v convertRect:v.bounds toView:w];
        if(CGRectGetMidY(r)<w.safeAreaInsets.top+115 && r.size.height<100)return YES;
    }
    return NO;
}
- (void)updateEntry:(UIWindow *)w {
    if(![self settingsVisible:w]){[self removeEntry];return;}
    if(self.entry.window==w)return;
    [self removeEntry];
    UIScrollView *best=nil;CGFloat area=0;
    id explicitScroll=GetObj(nativeSettings,@"collectionView");
    if([explicitScroll isKindOfClass:UIScrollView.class] && Visible(explicitScroll,w)) {best=explicitScroll;area=CGFLOAT_MAX;}
    for(UIView *v in Views(nativeSettings ? nativeSettings.view : w)){
        if(![v isKindOfClass:UIScrollView.class] || !Visible(v,w))continue;
        UIScrollView *sc=(UIScrollView *)v;CGRect r=[v convertRect:v.bounds toView:w];
        if(r.size.width<w.bounds.size.width*.7 || r.size.height<w.bounds.size.height*.32 || sc.contentSize.width>r.size.width*1.3)continue;
        CGFloat score=r.size.height*r.size.width;
        if(score>area){area=score;best=sc;}
    }
    // Refuse an arbitrary overlay if no settings scroll view is identified.
    if(!best)return;
    self.settingsScroll=best;self.originalInset=best.contentInset;
    CGFloat top=best.adjustedContentInset.top;
    BOOL wasAtTop=best.contentOffset.y<=-top+4;
    UIEdgeInsets inset=best.contentInset;inset.top+=78;best.contentInset=inset;
    self.entry=[UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *c=[UIButtonConfiguration plainButtonConfiguration];
    c.title=@"Настройки GlassTok";c.subtitle=@"Внешний вид · воспроизведение · приватность";
    c.image=[UIImage systemImageNamed:@"sparkle.magnifyingglass"];c.imagePadding=12;
    c.baseForegroundColor=Accent();c.contentInsets=NSDirectionalEdgeInsetsMake(10,14,10,14);
    self.entry.configuration=c;self.entry.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeading;
    self.entry.backgroundColor=[UIColor colorWithRed:.05 green:.15 blue:.17 alpha:.98];
    self.entry.layer.cornerRadius=20;self.entry.layer.borderWidth=1;
    self.entry.layer.borderColor=[Accent() colorWithAlphaComponent:.4].CGColor;
    self.entry.frame=CGRectMake(12,-78,MAX(80,best.bounds.size.width-24),68);
    self.entry.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    self.entry.accessibilityIdentifier=@"glasstok.settings.entry";
    [self.entry addTarget:self action:@selector(openPanel) forControlEvents:UIControlEventTouchUpInside];
    [best addSubview:self.entry];
    if(wasAtTop)[best setContentOffset:CGPointMake(best.contentOffset.x,-best.adjustedContentInset.top) animated:NO];
}
- (void)restoreStyle {
    for(UIView *v in self.styled.keyEnumerator){
        NSDictionary *o=[self.styled objectForKey:v];
        for(UIView *child in [v.subviews copy])if(child.tag==927104)[child removeFromSuperview];
        v.backgroundColor=o[@"bg"]==NSNull.null?nil:o[@"bg"];
        v.tintColor=o[@"tint"]==NSNull.null?nil:o[@"tint"];
        v.layer.cornerRadius=[o[@"radius"] doubleValue];
        v.layer.borderWidth=[o[@"width"] doubleValue];
        id col=o[@"border"];v.layer.borderColor=col==NSNull.null?NULL:(__bridge CGColorRef)col;
        if([v isKindOfClass:UIButton.class] && o[@"image"]) {
            [(UIButton *)v setImage:o[@"image"]==NSNull.null?nil:o[@"image"] forState:UIControlStateNormal];
        }
    }
    [self.styled removeAllObjects];
}
- (void)style:(UIWindow *)w {
    if(!Flag(@"theme")){[self restoreStyle];return;}
    NSDictionary *icons=@{@"home":@"sparkle.house.fill",@"главная":@"house.lodge.fill",@"friends":@"person.2.wave.2",@"друзья":@"person.2.wave.2",@"inbox":@"tray.full",@"входящие":@"tray.full",@"profile":@"person.crop.circle",@"профиль":@"person.crop.circle",@"search":@"magnifyingglass.circle",@"поиск":@"magnifyingglass.circle",@"like":@"heart.circle",@"нравится":@"heart.circle",@"comment":@"bubble.left.and.bubble.right",@"comments":@"bubble.left.and.bubble.right",@"комментарии":@"bubble.left.and.bubble.right",@"share":@"arrowshape.turn.up.right.circle",@"поделиться":@"arrowshape.turn.up.right.circle",@"favorites":@"bookmark.circle",@"избранное":@"bookmark.circle"};
    UIColor *accent=Accent();
    NSInteger palette=Num(@"palette");
    if(palette==1)accent=[UIColor colorWithRed:.72 green:.66 blue:1 alpha:1];
    if(palette==2)accent=[UIColor colorWithRed:1 green:.72 blue:.45 alpha:1];
    for(UIView *v in Views(w)){
        if(!Visible(v,w) || v==self.entry || (self.entry && [v isDescendantOfView:self.entry]))continue;
        BOOL bar=[v isKindOfClass:UITabBar.class]||[v isKindOfClass:UINavigationBar.class]||
            IsClass(v,@"TTKAYTabbarView")||IsClass(v,@"AWESlidingTabbarView")||IsClass(v,@"TTKProfileTabBarView")||IsClass(v,@"TTKInboxTabBarView");
        BOOL profile=IsClass(v,@"TTKProfileHeaderView")||IsClass(v,@"TTKProfileHeaderTopContainerView")||IsClass(v,@"TTKFeedRightInteractionStackView")||IsClass(v,@"TTKFeedInteractionTopView");
        if(v.tag==927104 || [v isKindOfClass:UIVisualEffectView.class])continue;
        BOOL nativeButton=IsClass(v,@"AWETabBarButton")||IsClass(v,@"AWETabBarPlusButton");
        NSString *sym=icons[Mark(v)];
        BOOL button=sym && [v isKindOfClass:UIButton.class] && v.bounds.size.width<=120 && v.bounds.size.height<=100;
        if(!bar && !button && !profile && !nativeButton)continue;
        if(![self.styled objectForKey:v]){
            NSMutableDictionary *old=[@{@"bg":v.backgroundColor?:NSNull.null,@"tint":v.tintColor?:NSNull.null,@"radius":@(v.layer.cornerRadius),@"width":@(v.layer.borderWidth),@"border":v.layer.borderColor?(__bridge id)v.layer.borderColor:NSNull.null} mutableCopy];
            if(button)old[@"image"]=[(UIButton *)v imageForState:UIControlStateNormal]?:NSNull.null;
            [self.styled setObject:old forKey:v];
        }
        v.tintColor=accent;v.layer.cornerRadius=(bar||profile)?22:MIN(18,v.bounds.size.height/2);
        v.layer.borderWidth=.75;v.layer.borderColor=[accent colorWithAlphaComponent:.25].CGColor;
        if(bar || profile) {
            v.backgroundColor=UIColor.clearColor;
            v.layer.borderWidth=0;
            UIVisualEffectView *g=nil;for(UIView *child in v.subviews)if(child.tag==927104 && [child isKindOfClass:UIVisualEffectView.class]){g=(UIVisualEffectView *)child;break;}
            if(!g) {
                g=[[UIVisualEffectView alloc] initWithEffect:GlassEffect()];
                g.tag=927104;g.userInteractionEnabled=NO;
                g.accessibilityElementsHidden=YES;
                g.layer.cornerCurve=kCACornerCurveContinuous;
                g.clipsToBounds=YES;
                [v insertSubview:g atIndex:0];
                if(!UIAccessibilityIsReduceMotionEnabled()) {
                    g.transform=CGAffineTransformMakeScale(.94,.88);g.alpha=0;
                    [UIView animateWithDuration:.42 delay:0 usingSpringWithDamping:.78 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{g.transform=CGAffineTransformIdentity;g.alpha=1;} completion:nil];
                }
            }
            CGRect b=v.bounds;
            CGFloat dx=bar?MIN(12,b.size.width*.06):MIN(6,b.size.width*.04);
            CGFloat dy=bar?MIN(4,b.size.height*.09):MIN(4,b.size.height*.04);
            g.frame=CGRectInset(b,dx,dy);
            g.layer.cornerRadius=MIN(bar?30:25,g.bounds.size.height*.5);
            g.layer.borderWidth=.75;
            g.layer.borderColor=[UIColor.whiteColor colorWithAlphaComponent:.23].CGColor;
            g.contentView.backgroundColor=[accent colorWithAlphaComponent:.055];
        } else {
            v.backgroundColor=[UIColor colorWithWhite:.12 alpha:.35];
        }
        if(button && Flag(@"icons")){
            UIImage *im=[UIImage systemImageNamed:sym];
            if(im && [(UIButton *)v imageForState:UIControlStateNormal])[(UIButton *)v setImage:im forState:UIControlStateNormal];
        } else if(button) {
            id old=[self.styled objectForKey:v][@"image"];
            if(old && old!=NSNull.null)[(UIButton *)v setImage:old forState:UIControlStateNormal];
        }
    }
}
- (void)unlock {
    if(self.authenticating)return;
    id<GGAuth> ctx=Auth();NSError *error=nil;
    if(!ctx || ![ctx canEvaluatePolicy:2 error:&error]){
        // Do not permanently lock users out if host cannot provide authentication.
        SetNum(@"lock",0);self.needsUnlock=NO;[self.lockScreen removeFromSuperview];self.lockScreen=nil;return;
    }
    self.authenticating=YES;
    [ctx evaluatePolicy:2 localizedReason:@"Разблокировать GlassTok" reply:^(BOOL ok,NSError *e){
        dispatch_async(dispatch_get_main_queue(), ^{
            (void)e; self.authenticating=NO;
            if(ok){self.needsUnlock=NO;[self.lockScreen removeFromSuperview];self.lockScreen=nil;}
        });
    }];
}
- (BOOL)checkLock:(UIWindow *)w {
    if(!Flag(@"lock") || !self.needsUnlock){[self.lockScreen removeFromSuperview];self.lockScreen=nil;return NO;}
    if(self.lockScreen.window!=w){
        [self.lockScreen removeFromSuperview];
        UIView *v=[[UIView alloc] initWithFrame:w.bounds];v.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        v.backgroundColor=[UIColor colorWithRed:.025 green:.055 blue:.07 alpha:1];self.lockScreen=v;
        UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[[self label:@"GlassTok" size:34 bold:YES],[self label:@"Приложение заблокировано" size:16 bold:NO],[self action:@"Разблокировать" selector:@selector(unlock)]]];
        stack.axis=UILayoutConstraintAxisVertical;stack.spacing=16;stack.translatesAutoresizingMaskIntoConstraints=NO;[v addSubview:stack];[w addSubview:v];
        [NSLayoutConstraint activateConstraints:@[[stack.centerYAnchor constraintEqualToAnchor:v.centerYAnchor],[stack.leadingAnchor constraintEqualToAnchor:v.leadingAnchor constant:36],[stack.trailingAnchor constraintEqualToAnchor:v.trailingAnchor constant:-36]]];
        [self unlock];
    }
    if(self.lockScreen)[w bringSubviewToFront:self.lockScreen];
    return self.needsUnlock;
}
- (BOOL)homeVisible:(UIWindow *)w {
    NSSet *names=[NSSet setWithArray:@[@"for you",@"following",@"рекомендации",@"для вас",@"подписки",@"сіз үшін"]];
    for(UIView *v in Views(w)){
        if(!Visible(v,w)||![names containsObject:Mark(v)])continue;
        CGRect r=[v convertRect:v.bounds toView:w];
        if(CGRectGetMidY(r)<w.safeAreaInsets.top+100 && r.size.height<80)return YES;
    }
    return NO;
}
- (UIScrollView *)candidate:(UIWindow *)w {
    UIScrollView *best=nil; CGFloat score=0;
    for(UIView *v in Views(w)){
        if(![v isKindOfClass:UIScrollView.class] || !Visible(v,w))continue;
        UIScrollView *s=(UIScrollView *)v;
        if (!s.scrollEnabled || s.bounds.size.height<w.bounds.size.height*.62 || s.bounds.size.width<w.bounds.size.width*.75) continue;
        CGFloat h=s.bounds.size.height;
        if(s.contentSize.height<h*1.35 || s.contentSize.width>s.bounds.size.width*1.35)continue;
        BOOL page=s.pagingEnabled;
        if([s isKindOfClass:UICollectionView.class]){
            for(UICollectionViewCell *c in ((UICollectionView *)s).visibleCells)
                if(c.bounds.size.height>=h*.72)page=YES;
        }
        if([s isKindOfClass:UITableView.class]){
            for(UITableViewCell *c in ((UITableView *)s).visibleCells)
                if(c.bounds.size.height>=h*.72)page=YES;
        }
        if(!page)continue;
        CGFloat a=h*s.bounds.size.width;
        if(a>score){best=s;score=a;}
    }return best;
}
- (UIView *)currentCell:(UIScrollView *)s {
    NSArray *cells=nil;
    if([s isKindOfClass:UICollectionView.class])cells=((UICollectionView *)s).visibleCells;
    if([s isKindOfClass:UITableView.class])cells=((UITableView *)s).visibleCells;
    if(!cells.count)return nil;
    UIView *best=nil; CGFloat max=0;
    for(UIView *c in cells){
        CGRect r=CGRectIntersection([c convertRect:c.bounds toView:s],s.bounds);
        CGFloat a=CGRectIsNull(r)?0:r.size.width*r.size.height;
        if(a>max){max=a;best=c;}
    }
    return best;
}
- (BOOL)advance {
    UIScrollView *s=self.feed;
    if(!s || s.dragging || s.decelerating || s.tracking || self.moving || self.panel)return NO;
    CGFloat max=MAX(-s.adjustedContentInset.top,s.contentSize.height-s.bounds.size.height+s.adjustedContentInset.bottom);
    CGFloat y=MIN(max,s.contentOffset.y+s.bounds.size.height);
    if(y-s.contentOffset.y<24)return NO;
    self.moving=YES; self.lastChange=NSProcessInfo.processInfo.systemUptime;
    [s setContentOffset:CGPointMake(s.contentOffset.x,y) animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{self.moving=NO;});
    return YES;
}
- (void)selectFeed {
    [self closePanel]; UIWindow *w=Window();
    self.feed=w?[self candidate:w]:nil;
    self.lastOffset=-CGFLOAT_MAX;
    self.feedState=self.feed?@"Лента выбрана":@"Лента не найдена — открой полноэкранное видео";
    [self openPanel];
}
- (void)applyQuality {
    if(!qualityOriginal)qualityOriginal=[NSMapTable weakToStrongObjectsMapTable];
    NSInteger q=Num(@"quality");
    for(AVPlayer *p in players.allObjects){
        AVPlayerItem *i=p.currentItem; if(!i)continue;
        NSArray<NSNumber *> *o=[qualityOriginal objectForKey:i];
        if(q==0){
            if(o){i.preferredPeakBitRate=o[0].doubleValue;i.preferredMaximumResolution=CGSizeMake(o[1].doubleValue,o[2].doubleValue);[qualityOriginal removeObjectForKey:i];}
            continue;
        }
        if(!o){ CGSize old=i.preferredMaximumResolution;[qualityOriginal setObject:@[@(i.preferredPeakBitRate),@(old.width),@(old.height)] forKey:i];}
        if(q==1){i.preferredPeakBitRate=1500000;i.preferredMaximumResolution=CGSizeMake(1280,1280);}
        else if(q==2){i.preferredPeakBitRate=4500000;i.preferredMaximumResolution=CGSizeMake(1920,1920);}
        else {i.preferredPeakBitRate=0;i.preferredMaximumResolution=CGSizeZero;}
    }
}
- (void)tick {
    UIWindow *w=Window();
    if(!w || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    if(self.window!=w){[self restoreUI];[self restoreStyle];[self removeEntry];[self closePanel];self.feed=nil;self.window=w;}
    InstallNative();
    if([self checkLock:w])return;
    if(!self.panel && (++self.tickCount%3==1)){[self updateEntry:w];[self style:w];}
    if(!self.panel && !self.settingsScroll && Flag(@"detect") && [self homeVisible:w] && (!self.feed || !Visible(self.feed,w))){
        self.feed=[self candidate:w];self.lastOffset=-CGFLOAT_MAX;
        if(self.feed)self.feedState=@"Лента распознана";
    }
    [self applyQuality];
    if(self.panel){[w bringSubviewToFront:self.panel];[self refreshStatus];return;}
    UIViewController *f=nativeFeed;
    if(!f || !f.isViewLoaded || !Visible(f.view,w)) {f=FindVC(w,@"AWENewFeedTableViewController");nativeFeed=f;}
    if(f && f.isViewLoaded && Visible(f.view,w) && GetBool(f,@"isCurrentFeedVCEqualsSelf",NO) && !self.settingsScroll && !w.rootViewController.presentedViewController && !(nativeComments && nativeComments.isViewLoaded && Visible(nativeComments.view,w))){
        id model=GetObj(f,@"currentAweme");
        if(!model || !IsClass(model,@"AWEAwemeModel")){self.feedState=@"Ожидание модели видео";return;}
        NSString *identifier=GetObj(f,@"currentAwemeID");
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        if(![identifier isKindOfClass:NSString.class]||!identifier.length)identifier=[NSString stringWithFormat:@"%p",model];
        if(![self.nativeID isEqual:identifier]){self.nativeID=identifier;self.lastChange=now;[self restoreUI];}
        self.feedState=@"TikTok: нативная лента 48.3.0";
        UIScrollView *sc=GetObj(f,@"tableView");
        if(![sc isKindOfClass:UIScrollView.class]||sc.dragging||sc.decelerating||sc.tracking)return;
        BOOL skip=(Flag(@"ads")&&(GetBool(model,@"isAds",NO)||GetBool(model,@"isCPCAd",NO)||GetBool(model,@"isBiddingAdVideo",NO)))||(Flag(@"live")&&GetBool(model,@"isLive",NO));
        if((skip&&now-self.lastChange>1)||(Flag(@"auto")&&now-self.lastChange>=MAX(5,Num(@"interval")))){
            if(now-self.lastSkip>2&&CallVoid(f,@"scrollToNextVideo")){self.lastSkip=now;self.lastChange=now;if(skip)self.skipped++;}
            return;
        }
        if(Flag(@"hide")){
            for(UIView *v in Views(f.view))if(IsClass(v,@"TTKFeedRightInteractionStackView")&&Visible(v,w)&&![self.hiddenViews objectForKey:v]){[self.hiddenViews setObject:@(v.hidden) forKey:v];v.hidden=YES;}
        }else [self restoreUI];
        return;
    }
    // Do not advance unrelated custom pages when a verified native feed isn't active.
    if(nativeHooks){[self restoreUI];return;}
    UIScrollView *s=self.feed;
    if(!s || !Visible(s,w) || self.settingsScroll || ![self homeVisible:w] || w.rootViewController.presentedViewController){
        if(s && !Visible(s,w)){self.feed=nil;self.feedState=@"Лента потеряна — выбери снова";}
        [self restoreUI]; return;
    }
    CGFloat y=s.contentOffset.y; NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    if(fabs(y-self.lastOffset)>12){[self restoreUI];self.lastOffset=y;self.lastChange=now;}
    if(s.dragging || s.decelerating || s.tracking || self.moving)return;
    UIView *cell=[self currentCell:s]; NSArray<UIView *> *nodes=cell?Views(cell):@[];
    BOOL skip=NO;
    for(UIView *v in nodes){
        if(!Visible(v,w))continue;
        if(v.bounds.size.height>80 || v.bounds.size.width>s.bounds.size.width*.65)continue;
        GGTag tag=GGClassifyLabel(Mark(v).UTF8String);
        if(GGShouldSkip(tag,Flag(@"ads"),Flag(@"live"))){skip=YES;break;}
    }
    if(skip && now-self.lastChange>1.0){
        if([self advance]) self.skipped++;
        return;
    }
    if(Flag(@"hide")){
        NSSet *labels=[NSSet setWithArray:@[@"like",@"comment",@"comments",@"share",@"favorite",@"favorites",@"лайк",@"нравится",@"комментарии",@"поделиться",@"избранное",@"ұнату",@"бөлісу"]];
        for(UIView *v in nodes)
            if(Visible(v,w) && ([v isKindOfClass:UIControl.class] || (v.accessibilityTraits&UIAccessibilityTraitButton)) && [labels containsObject:Mark(v)] && ![self.hiddenViews objectForKey:v]){
                [self.hiddenViews setObject:@(v.hidden) forKey:v];v.hidden=YES;
            }
    }else [self restoreUI];
    if(Flag(@"auto") && now-self.lastChange>=MAX(5,Num(@"interval"))) [self advance];
}
- (UILabel *)label:(NSString *)text size:(CGFloat)size bold:(BOOL)bold {
    UILabel *l=[UILabel new];l.text=text;l.textColor=UIColor.whiteColor;l.numberOfLines=0;
    l.font=bold?[UIFont systemFontOfSize:size weight:UIFontWeightSemibold]:[UIFont systemFontOfSize:size];return l;
}
- (UIButton *)action:(NSString *)name selector:(SEL)sel {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:name forState:UIControlStateNormal]; b.tintColor=Accent();
    b.backgroundColor=[UIColor colorWithWhite:1 alpha:.12];b.layer.cornerRadius=12;
    b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    return b;
}
- (void)addSwitch:(NSString *)name key:(NSString *)key {
    UIStackView *row=[[UIStackView alloc] initWithArrangedSubviews:@[[self label:name size:15 bold:NO]]];
    row.axis=UILayoutConstraintAxisHorizontal;row.alignment=UIStackViewAlignmentCenter;row.spacing=8;
    UISwitch *s=[UISwitch new]; s.accessibilityIdentifier=key;s.on=Flag(key);s.onTintColor=Accent();
    [s addTarget:self action:@selector(changeSwitch:) forControlEvents:UIControlEventValueChanged];
    [row addArrangedSubview:s];[self.settings addArrangedSubview:row];
}
- (void)changeSwitch:(UISwitch *)s {
    if([s.accessibilityIdentifier isEqualToString:@"lock"] && s.on){
        id<GGAuth> ctx=Auth();NSError *err=nil;
        if(!ctx || ![ctx canEvaluatePolicy:2 error:&err]){
            s.on=NO;SetNum(@"lock",0);
            self.status.text=@"Биометрия недоступна: LiveContainer или приложение не предоставляет разрешение.";return;
        }
        [ctx evaluatePolicy:2 localizedReason:@"Подтвердить включение защиты GlassTok" reply:^(BOOL ok,NSError *e){
            dispatch_async(dispatch_get_main_queue(),^{(void)e; s.on=ok;SetNum(@"lock",ok);});
        }];return;
    }
    SetNum(s.accessibilityIdentifier,s.on);
    if(!Flag(@"theme") || [s.accessibilityIdentifier isEqualToString:@"icons"])[self restoreStyle];if(!Flag(@"hide"))[self restoreUI];self.lastChange=NSProcessInfo.processInfo.systemUptime;}
- (void)segment:(NSString *)title key:(NSString *)key values:(NSArray *)values {
    [self.settings addArrangedSubview:[self label:title size:13 bold:YES]];
    UISegmentedControl *s=[[UISegmentedControl alloc] initWithItems:values];s.accessibilityIdentifier=key;
    s.selectedSegmentIndex=MIN(MAX(Num(key),0),(NSInteger)values.count-1);
    [s setTitleTextAttributes:@{NSForegroundColorAttributeName:UIColor.whiteColor} forState:UIControlStateNormal];
    [s setTitleTextAttributes:@{NSForegroundColorAttributeName:UIColor.blackColor} forState:UIControlStateSelected];
    s.selectedSegmentTintColor=Accent();
    [s addTarget:self action:@selector(changeSegment:) forControlEvents:UIControlEventValueChanged];[self.settings addArrangedSubview:s];
}
- (void)changeSegment:(UISegmentedControl *)s {
    SetNum(s.accessibilityIdentifier,s.selectedSegmentIndex);if([s.accessibilityIdentifier isEqualToString:@"palette"])[self restoreStyle];
    if([s.accessibilityIdentifier isEqualToString:@"speed"]){
        double rate=Speed();if(nativePlayer&&PlayerRate)PlayerRate(nativePlayer,@selector(setPlaybackRate:),rate>0?rate:1);
        float speed=Speed();for(AVPlayer *p in players.allObjects)if(p.rate>0 && OrigSetRate)OrigSetRate(p,@selector(setRate:),speed>0?speed:1);
    } [self applyQuality];
}
- (void)changeInterval:(UISlider *)s {SetNum(@"interval",(NSInteger)roundf(s.value));[self refreshStatus];}
- (void)refreshStatus {
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
    self.status.text=[NSString stringWithFormat:@"GlassTok V4 · TikTok %@\nНативные API: %@ · пропущено: %lu\n%@ · интервал %ld с",version,nativeHooks?@"подключены":@"ожидание",(unsigned long)self.skipped,self.feedState,(long)MAX(5,Num(@"interval"))];
}
- (void)closePanel {[self.panel removeFromSuperview];self.panel=nil;self.settings=nil;self.status=nil;self.lastChange=NSProcessInfo.processInfo.systemUptime;}
- (void)openPanel {
    if(self.panel){[self closePanel];return;}
    UIWindow *w=Window();if(!w)return;
    UIView *back=[UIView new];back.translatesAutoresizingMaskIntoConstraints=NO;back.backgroundColor=[UIColor colorWithWhite:0 alpha:.42];
    [w addSubview:back];self.panel=back;
    [NSLayoutConstraint activateConstraints:@[[back.leadingAnchor constraintEqualToAnchor:w.leadingAnchor],[back.trailingAnchor constraintEqualToAnchor:w.trailingAnchor],[back.topAnchor constraintEqualToAnchor:w.topAnchor],[back.bottomAnchor constraintEqualToAnchor:w.bottomAnchor]]];
    UIVisualEffectView *glass=[[UIVisualEffectView alloc] initWithEffect:GlassEffect()];
    glass.translatesAutoresizingMaskIntoConstraints=NO;glass.layer.cornerRadius=32;glass.layer.cornerCurve=kCACornerCurveContinuous;glass.clipsToBounds=YES;glass.layer.borderColor=[Accent() colorWithAlphaComponent:.42].CGColor;glass.layer.borderWidth=1;
    [back addSubview:glass];
    NSLayoutConstraint *width=[glass.widthAnchor constraintEqualToConstant:380];width.priority=UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[width,[glass.centerXAnchor constraintEqualToAnchor:back.centerXAnchor],[glass.leadingAnchor constraintGreaterThanOrEqualToAnchor:back.leadingAnchor constant:15],[glass.trailingAnchor constraintLessThanOrEqualToAnchor:back.trailingAnchor constant:-15],[glass.topAnchor constraintEqualToAnchor:back.safeAreaLayoutGuide.topAnchor constant:12],[glass.bottomAnchor constraintEqualToAnchor:back.safeAreaLayoutGuide.bottomAnchor constant:-12]]];
    UIScrollView *scroll=[UIScrollView new];scroll.translatesAutoresizingMaskIntoConstraints=NO;[glass.contentView addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[[scroll.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:glass.contentView.trailingAnchor],[scroll.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor],[scroll.bottomAnchor constraintEqualToAnchor:glass.contentView.bottomAnchor]]];
    self.settings=[UIStackView new];self.settings.axis=UILayoutConstraintAxisVertical;self.settings.spacing=12;self.settings.translatesAutoresizingMaskIntoConstraints=NO;[scroll addSubview:self.settings];
    [NSLayoutConstraint activateConstraints:@[[self.settings.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:16],[self.settings.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-18],[self.settings.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],[self.settings.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],[self.settings.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32]]];
    [self.settings addArrangedSubview:[self label:@"Настройки GlassTok" size:25 bold:YES]];
    [self.settings addArrangedSubview:[self action:@"Готово" selector:@selector(closePanel)]];
    self.status=[self label:@"" size:12 bold:NO];[self.settings addArrangedSubview:self.status];[self refreshStatus];
    [self.settings addArrangedSubview:[self label:@"ОФОРМЛЕНИЕ" size:13 bold:YES]];
    [self addSwitch:@"Оформление Aurora Glass" key:@"theme"];
    [self addSwitch:@"Новые значки" key:@"icons"];
    [self segment:@"Акцент" key:@"palette" values:@[@"Мята",@"Ирис",@"Янтарь"]];
    [self.settings addArrangedSubview:[self label:@"ЛЕНТА И ПРОИГРЫВАТЕЛЬ" size:13 bold:YES]];
    [self addSwitch:@"Распознавать ленту автоматически" key:@"detect"];
    [self addSwitch:@"Пропуск помеченной рекламы" key:@"ads"];
    [self addSwitch:@"Пропуск LIVE" key:@"live"];
    [self addSwitch:@"Автоматическая прокрутка" key:@"auto"];
    [self addSwitch:@"Скрыть распознанные кнопки" key:@"hide"];
    [self.settings addArrangedSubview:[self label:@"Интервал прокрутки (5–60 секунд)" size:13 bold:YES]];
    UISlider *slider=[UISlider new];slider.minimumValue=5;slider.maximumValue=60;slider.value=MAX(5,Num(@"interval"));[slider addTarget:self action:@selector(changeInterval:) forControlEvents:UIControlEventValueChanged];[self.settings addArrangedSubview:slider];
    [self segment:@"Скорость (встроенный плеер)" key:@"speed" values:@[@"Авто",@"0.5",@"0.75",@"1",@"1.25",@"1.5",@"2"]];
    [self segment:@"Качество (только стандартный AVPlayer)" key:@"quality" values:@[@"Авто",@"Эконом",@"HD",@"Макс"]];
    [self.settings addArrangedSubview:[self label:@"ЗАГРУЗКИ" size:13 bold:YES]];
    [self.settings addArrangedSubview:[self label:@"Видео сохраняются через родное меню «Поделиться» → «Сохранить видео», если автор разрешил скачивание." size:13 bold:NO]];
    [self.settings addArrangedSubview:[self label:@"ПРИВАТНОСТЬ" size:13 bold:YES]];
    [self addSwitch:@"Блокировка при входе (Face ID / код)" key:@"lock"];
    [self.settings addArrangedSubview:[self label:@"Адаптировано к TikTok 48.3.0. Пропуск через модель ролика; качество AVPlayer — резервный режим. Блокировка защищает только интерфейс, не файлы контейнера." size:12 bold:NO]];
    [self.settings addArrangedSubview:[self action:@"Сбросить настройки" selector:@selector(reset)]];
    [back layoutIfNeeded];
    if(!UIAccessibilityIsReduceMotionEnabled()){
        back.alpha=0;glass.transform=CGAffineTransformConcat(CGAffineTransformMakeTranslation(0,24),CGAffineTransformMakeScale(.96,.96));
        [UIView animateWithDuration:.48 delay:0 usingSpringWithDamping:.82 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{back.alpha=1;glass.transform=CGAffineTransformIdentity;} completion:nil];
    }
}
- (void)reset {
    for(NSString *k in @[@"ads",@"live",@"auto",@"hide",@"speed",@"quality",@"theme",@"icons",@"palette",@"detect",@"lock"])[D() removeObjectForKey:K(k)];
    SetNum(@"interval",15);[self restoreStyle];[self restoreUI];[self applyQuality];
    for(AVPlayer *p in players.allObjects)if(p.rate>0 && OrigSetRate)OrigSetRate(p,@selector(setRate:),1);
    self.feed=nil;self.feedState=@"Лента не выбрана";[self closePanel];[self openPanel];
}
- (void)saveVideo {
    [self closePanel]; UIWindow *w=Window(); UIViewController *vc=Top(w.rootViewController);
    if(!vc)return;
    // Intentionally use the official TikTok Save Video action when it is already exposed.
    NSSet *names=[NSSet setWithArray:@[@"save video",@"сохранить видео",@"скачать видео",@"видеоны сақтау"]];
    for(UIView *v in Views(w)){
        if(!Visible(v,w)||![names containsObject:Mark(v)])continue;
        if([v isKindOfClass:UIButton.class]){[(UIButton *)v sendActionsForControlEvents:UIControlEventTouchUpInside];return;}
        if([v accessibilityActivate])return;
    }
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Сохранение видео" message:@"Открой в TikTok меню «Поделиться» → «Сохранить видео». Если кнопка уже доступна, Glass может вызвать её. Видео с запрещённым скачиванием не извлекается." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Понятно" style:UIAlertActionStyleDefault handler:nil]];[vc presentViewController:a animated:YES completion:nil];
}
@end
static GGController *controller;
__attribute__((constructor)) static void GGInit(void) {
    @autoreleasepool {
        NSString *bid=NSBundle.mainBundle.bundleIdentifier;
        NSString *v=NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
        if(![bid isEqualToString:@"com.zhiliaoapp.musically"] && !NSClassFromString(@"AWEAwemeModel"))return;
        if([bid isEqualToString:@"com.zhiliaoapp.musically"] && v.length && ![v isEqualToString:@"48.3.0"])return;
        [D() registerDefaults:@{K(@"interval"):@15,K(@"theme"):@YES,K(@"icons"):@YES,K(@"detect"):@YES}];
        HookPlayer();
        dispatch_async(dispatch_get_main_queue(),^{InstallNative();controller=[GGController new];});
    }
}
