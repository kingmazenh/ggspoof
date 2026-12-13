#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#define D [NSUserDefaults standardUserDefaults]

static id (*orig)(id, SEL, NSString *, NSDictionary *);
static id repl(id self, SEL _cmd, NSString *s, NSDictionary *a) {
    NSString *r = [D stringForKey:@"gg_real"];
    NSString *f = [D stringForKey:@"gg_fake"];
    if (r.length && f.length && [s containsString:r]) {
        s = [s stringByReplacingOccurrencesOfString:r withString:f];
    }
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
    UIViewController *vc = ((UIWindow *)g.view).rootViewController;

    UIAlertController *al = [UIAlertController alertControllerWithTitle:@"Spoof" message:nil preferredStyle:UIAlertControllerStyleAlert];
    for (NSString *k in @[@"gg_real", @"gg_fake", @"tg_username"]) {
        [al addTextFieldWithConfigurationHandler:^(UITextField *t) {
            t.placeholder = k;
            t.text = [D stringForKey:k];
        }];
    }

    [al addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        [D setObject:al.textFields[0].text forKey:@"gg_real"];
        [D setObject:al.textFields[1].text forKey:@"gg_fake"];
        [D setObject:al.textFields[2].text forKey:@"tg_username"];
        [D synchronize];
    }]];

    [al addAction:[UIAlertAction actionWithTitle:@"Fetch Telegram" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
        NSString *user = al.textFields[2].text;
        if (!user.length) user = [D stringForKey:@"tg_username"];
        if (user.length) [self fetchTelegram:user from:vc];
    }]];

    [al addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:al animated:YES completion:nil];
}

+ (void)fetchTelegram:(NSString *)username from:(UIViewController *)vc {
    username = [username stringByReplacingOccurrencesOfString:@"@" withString:@""];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://t.me/%@", username]];

    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        if (err || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showAlert:@"خطأ" msg:err.localizedDescription ?: @"فشل الجلب" on:vc];
            });
            return;
        }
        NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (!html) return;

        NSString *name = [self extractMeta:html key:@"og:title"] ?: [self extractClass:html class:@"tgme_page_title"];
        NSString *bio  = [self extractMeta:html key:@"og:description"] ?: [self extractClass:html class:@"tgme_page_description"];
        NSString *avatarURL = [self extractMeta:html key:@"og:image"];

        name = [[name stringByReplacingOccurrencesOfString:@"✔" withString:@""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        bio  = [bio stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *msg = [NSString stringWithFormat:@"الاسم: %@\n\nالبايو: %@\n\nالأفاتار: %@", name ?: @"—", bio ?: @"—", avatarURL ?: @"—"];
            UIAlertController *info = [UIAlertController alertControllerWithTitle:@"تم الجلب" message:msg preferredStyle:UIAlertControllerStyleAlert];

            if (name) [info addAction:[UIAlertAction actionWithTitle:@"حط الاسم في Fake" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [D setObject:name forKey:@"gg_fake"]; [D synchronize];
            }]];
            if (bio) [info addAction:[UIAlertAction actionWithTitle:@"حط البايو في Fake" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [D setObject:bio forKey:@"gg_fake"]; [D synchronize];
            }]];
            if (avatarURL) [info addAction:[UIAlertAction actionWithTitle:@"حمل الأفاتار" style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
                [self downloadAvatar:avatarURL];
            }]];
            [info addAction:[UIAlertAction actionWithTitle:@"تمام" style:UIAlertActionStyleCancel handler:nil]];
            [vc presentViewController:info animated:YES completion:nil];
        });
    }] resume];
}

+ (NSString *)extractMeta:(NSString *)html key:(NSString *)key {
    NSString *pattern = [NSString stringWithFormat:@"<meta\\s+property=\"%@\"\\s+content=\"([^\"]*)\"", key];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    return (m.numberOfRanges > 1) ? [html substringWithRange:[m rangeAtIndex:1]] : nil;
}

+ (NSString *)extractClass:(NSString *)html class:(NSString *)cls {
    NSString *pattern = [NSString stringWithFormat:@"class=\"%@\"[^>]*>\\s*([^<]+)", cls];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    return (m.numberOfRanges > 1) ? [[html substringWithRange:[m rangeAtIndex:1]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;
}

+ (void)downloadAvatar:(NSString *)urlStr {
    NSURL *url = [NSURL URLWithString:urlStr];
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        if (!data) return;
        NSString *path = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"tg_avatar.jpg"];
        [data writeToFile:path atomically:YES];
        [D setObject:path forKey:@"tg_avatar_path"];
        [D synchronize];
    }] resume];
}

+ (void)showAlert:(NSString *)title msg:(NSString *)msg on:(UIViewController *)vc {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}

@end

__attribute__((constructor)) static void start(void) {
    Class c = NSClassFromString(@"NSConcreteAttributedString");
    SEL s = @selector(initWithString:attributes:);
    Method m = class_getInstanceMethod(c, s);
    if (!m) return;
    orig = (void *)method_getImplementation(m);
    if (!class_addMethod(c, s, (IMP)repl, method_getTypeEncoding(m)))
        method_setImplementation(m, (IMP)repl);

    [[NSNotificationCenter defaultCenter] addObserver:[GGMenu class] selector:@selector(attach:) name:UIWindowDidBecomeKeyNotification object:nil];
}
