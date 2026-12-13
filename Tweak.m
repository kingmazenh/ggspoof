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
    g.minimumPressDuration = 0.5;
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
        t.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    
    [al addAction:[UIAlertAction actionWithTitle:@"جلب وتطبيق الكل" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *username = [al.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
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
        
        // أفضل طريقة: og: meta tags
        NSString *name = [self extractMeta:html property:@"og:title"];
        NSString *bio  = [self extractMeta:html property:@"og:description"];
        NSString *avatarURL = [self extractMeta:html property:@"og:image"];
        
        // احتياط لو الـ og ما اشتغل
        if (!name.length) name = [self extractDiv:html className:@"tgme_page_title"];
        if (!bio.length)  bio  = [self extractDiv:html className:@"tgme_page_description"];
        if (!avatarURL.length) avatarURL = [self extractAvatar:html];
        
        name = [self clean:name];
        bio  = [self clean:bio];
        
        dispatch_async(dispatch_get_main_queue(), ^{
            if (name.length) {
                [D setObject:name forKey:@"gg_fake"];
                // غيّر "Lame" للاسم اللي تبي تستبدله حالياً
                [D setObject:@"Lame" forKey:@"gg_real"];
            }
            if (bio.length) {
                [D setObject:bio forKey:@"tg_bio"];
            }
            if (avatarURL.length && ![avatarURL hasPrefix:@"data:"]) {
                [self downloadAvatar:avatarURL];
            }
            
            NSString *msg = [NSString stringWithFormat:@"الاسم: %@\nالبايو: %@", 
                             name.length ? name : @"—", 
                             bio.length ? bio : @"—"];
            UIAlertController *done = [UIAlertController alertControllerWithTitle:@"تم الجلب" message:msg preferredStyle:UIAlertControllerStyleAlert];
            [done addAction:[UIAlertAction actionWithTitle:@"تمام" style:UIAlertActionStyleDefault handler:nil]];
            UIViewController *root = [UIApplication sharedApplication].keyWindow.rootViewController;
            while (root.presentedViewController) root = root.presentedViewController;
            [root presentViewController:done animated:YES completion:nil];
        });
    }] resume];
}

+ (NSString *)extractMeta:(NSString *)html property:(NSString *)prop {
    NSString *pattern = [NSString stringWithFormat:@"<meta[^>]*property=\"%@\"[^>]*content=\"([^\"]*)\"", prop];
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:&error];
    if (!regex) return nil;
    NSTextCheckingResult *match = [regex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    if (match && match.numberOfRanges > 1) {
        return [html substringWithRange:[match rangeAtIndex:1]];
    }
    return nil;
}

+ (NSString *)extractDiv:(NSString *)html className:(NSString *)className {
    NSString *pattern = [NSString stringWithFormat:@"<div[^>]*class=\"[^\"]*%@[^\"]*\"[^>]*>(.*?)</div>", className];
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionDotMatchesLineSeparators | NSRegularExpressionCaseInsensitive error:&error];
    if (!regex) return nil;
    NSTextCheckingResult *match = [regex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    if (match && match.numberOfRanges > 1) {
        NSString *raw = [html substringWithRange:[match rangeAtIndex:1]];
        NSRegularExpression *tagRegex = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:nil];
        return [tagRegex stringByReplacingMatchesInString:raw options:0 range:NSMakeRange(0, raw.length) withTemplate:@""];
    }
    return nil;
}

+ (NSString *)extractAvatar:(NSString *)html {
    NSString *pattern = @"<img[^>]*class=\"[^\"]*tgme_page_photo_image[^\"]*\"[^>]*src=\"([^\"]+)\"";
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:&error];
    if (!regex) return nil;
    NSTextCheckingResult *match = [regex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    if (match && match.numberOfRanges > 1) {
        return [html substringWithRange:[match rangeAtIndex:1]];
    }
    return nil;
}

+ (NSString *)clean:(NSString *)str {
    if (!str) return nil;
    NSDictionary *entities = @{
        @"&amp;": @"&", @"&lt;": @"<", @"&gt;": @">",
        @"&quot;": @"\"", @"&#39;": @"'", @"&nbsp;": @" ",
        @"&#x27;": @"'", @"&apos;": @"'"
    };
    for (NSString *key in entities) {
        str = [str stringByReplacingOccurrencesOfString:key withString:entities[key]];
    }
    return [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (void)downloadAvatar:(NSString *)urlStr {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;
    
    [[[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *err) {
        if (!data) return;
        NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        NSString *path = [docs stringByAppendingPathComponent:@"tg_avatar.jpg"];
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
