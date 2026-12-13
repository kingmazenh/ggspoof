#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#define D [NSUserDefaults standardUserDefaults]

static id (*orig)(id, SEL, NSString *, NSDictionary *);
static id repl(id self, SEL _cmd, NSString *s, NSDictionary *a) {
    NSString *real = [D stringForKey:@"gg_real"];
    NSString *fake = [D stringForKey:@"gg_fake"];
    if (real.length && fake.length && [s containsString:real]) {
        s = [s stringByReplacingOccurrencesOfString:real withString:fake];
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
    g.minimumPressDuration = 0.6;
    [(UIWindow *)n.object addGestureRecognizer:g];
}

+ (void)open:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [self showMenu];
}

+ (void)showMenu {
    UIAlertController *al = [UIAlertController alertControllerWithTitle:@"Telegram Spoof" message:@"أدخل اليوزر فقط" preferredStyle:UIAlertControllerStyleAlert];
    
    [al addTextFieldWithConfigurationHandler:^(UITextField *t) {
        t.placeholder = @"username (بدون @)";
        t.text = [D stringForKey:@"tg_username"];
        t.autocapitalizationType = UITextAutocapitalizationTypeNone;
        t.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    
    [al addAction:[UIAlertAction actionWithTitle:@"جلب وتطبيق الكل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *username = al.textFields[0].text;
        if (username.length) {
            username = [username stringByReplacingOccurrencesOfString:@"@" withString:@""];
            [D setObject:username forKey:@"tg_username"];
            [self fetchAndApply:username];
        }
    }]];
    
    [al addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    
    UIViewController *root = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (root.presentedViewController) root = root.presentedViewController;
    [root presentViewController:al animated:YES completion:nil];
}

+ (void)fetchAndApply:(NSString *)username {
    NSString *urlStr = [NSString stringWithFormat:@"https://t.me/%@", username];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;
    
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        if (!data) return;
        NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (!html) return;
        
        NSString *name = [self extract:html pattern:@"<div class=\"tgme_page_title\">(.*?)</div>"];
        NSString *bio  = [self extract:html pattern:@"<div class=\"tgme_page_description\">(.*?)</div>"];
        NSString *avatarURL = [self extract:html pattern:@"<img class=\"tgme_page_photo_image\" src=\"(.*?)\""];
        
        name = [self clean:name];
        bio  = [self clean:bio];
        
        dispatch_async(dispatch_get_main_queue(), ^{
            if (name.length) {
                [D setObject:name forKey:@"gg_fake"];
                [D setObject:@"Lame" forKey:@"gg_real"]; // غيّر هذا حسب الاسم اللي تبيه تستبدله حالياً
            }
            if (bio.length) {
                // يمكنك حفظ البايو في مفتاح منفصل إذا تبي تستخدمه لاحقاً
                [D setObject:bio forKey:@"tg_bio"];
            }
            if (avatarURL.length) {
                [self downloadAvatar:avatarURL];
            }
            
            UIAlertController *done = [UIAlertController alertControllerWithTitle:@"تم" message:[NSString stringWithFormat:@"الاسم: %@\nالبايو: %@", name ?: @"—", bio ?: @"—"] preferredStyle:UIAlertControllerStyleAlert];
            [done addAction:[UIAlertAction actionWithTitle:@"تمام" style:UIAlertActionStyleDefault handler:nil]];
            UIViewController *root = [UIApplication sharedApplication].keyWindow.rootViewController;
            while (root.presentedViewController) root = root.presentedViewController;
            [root presentViewController:done animated:YES completion:nil];
        });
    }] resume];
}

+ (NSString *)extract:(NSString *)html pattern:(NSString *)pattern {
    NSError *error;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionDotMatchesLineSeparators error:&error];
    NSTextCheckingResult *match = [regex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    if (match && match.numberOfRanges > 1) {
        return [html substringWithRange:[match rangeAtIndex:1]];
    }
    return nil;
}

+ (NSString *)clean:(NSString *)str {
    if (!str) return nil;
    str = [str stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    str = [str stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
    str = [str stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
    str = [str stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
    str = [str stringByReplacingOccurrencesOfString:@"&#39;" withString:@"'"];
    str = [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return str;
}

+ (void)downloadAvatar:(NSString *)urlStr {
    if ([urlStr hasPrefix:@"data:"]) return; // نتجاهل الـ data URI
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;
    
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        if (!data) return;
        NSString *path = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"tg_avatar.jpg"];
        [data writeToFile:path atomically:YES];
        [D setObject:path forKey:@"tg_avatar_path"];
    }] resume];
}

@end

__attribute__((constructor)) static void start(void) {
    Class c = NSClassFromString(@"NSConcreteAttributedString");
    SEL s = @selector(initWithString:attributes:);
    Method m = class_getInstanceMethod(c, s);
    if (m) {
        orig = (void *)method_getImplementation(m);
        if (!class_addMethod(c, s, (IMP)repl, method_getTypeEncoding(m)))
            method_setImplementation(m, (IMP)repl);
    }
    [[NSNotificationCenter defaultCenter] addObserver:[GGMenu class] selector:@selector(attach:) name:UIWindowDidBecomeKeyNotification object:nil];
}
