#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#define D [NSUserDefaults standardUserDefaults]

static id (*orig)(id, SEL, NSString *, NSDictionary *);
static id repl(id self, SEL _cmd, NSString *s, NSDictionary *a) {
    NSString *r = [D stringForKey:@"gg_real"], *f = [D stringForKey:@"gg_fake"];
    if (r.length && f.length && [s containsString:r])
        s = [s stringByReplacingOccurrencesOfString:r withString:f];
    return orig(self, _cmd, s, a);
}

@interface GGMenu : NSObject
@end
@implementation GGMenu
+ (void)attach:(NSNotification *)n {
    static BOOL added;
    if (added) return;
    added = YES;
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(open:)];
    g.numberOfTouchesRequired = 3;
    [(UIWindow *)n.object addGestureRecognizer:g];
}
+ (void)open:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIAlertController *al = [UIAlertController alertControllerWithTitle:@"Spoof" message:nil preferredStyle:UIAlertControllerStyleAlert];
    for (NSString *k in @[@"gg_real", @"gg_fake"])
        [al addTextFieldWithConfigurationHandler:^(UITextField *t) {
            t.placeholder = k;
            t.text = [D stringForKey:k];
        }];
    [al addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        [D setObject:al.textFields[0].text forKey:@"gg_real"];
        [D setObject:al.textFields[1].text forKey:@"gg_fake"];
    }]];
    [((UIWindow *)g.view).rootViewController presentViewController:al animated:YES completion:nil];
}
@end

__attribute__((constructor)) static void start(void) {
    Class c = NSClassFromString(@"NSConcreteAttributedString");
    SEL s = @selector(initWithString:attributes:);
    Method m = class_getInstanceMethod(c, s);
    orig = (void *)method_getImplementation(m);
    if (!class_addMethod(c, s, (IMP)repl, method_getTypeEncoding(m)))
        method_setImplementation(m, (IMP)repl);
    [[NSNotificationCenter defaultCenter] addObserver:[GGMenu class] selector:@selector(attach:) name:UIWindowDidBecomeKeyNotification object:nil];
}
