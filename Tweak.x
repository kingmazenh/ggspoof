#import <UIKit/UIKit.h>

@interface NSConcreteAttributedString : NSAttributedString
@end
@interface UIWindow (GG)
- (void)gg_open:(UILongPressGestureRecognizer *)g;
@end

#define D NSUserDefaults.standardUserDefaults

%hook NSConcreteAttributedString
- (instancetype)initWithString:(NSString *)s attributes:(NSDictionary *)a {
    NSString *r = [D stringForKey:@"gg_real"], *f = [D stringForKey:@"gg_fake"];
    if (r.length && f.length && [s containsString:r])
        s = [s stringByReplacingOccurrencesOfString:r withString:f];
    return %orig(s, a);
}
%end

%hook UIWindow
- (void)becomeKeyWindow {
    %orig;
    static BOOL added;
    if (added) return;
    added = YES;
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(gg_open:)];
    g.numberOfTouchesRequired = 3;
    [self addGestureRecognizer:g];
}
%new
- (void)gg_open:(UILongPressGestureRecognizer *)g {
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
    [self.rootViewController presentViewController:al animated:YES completion:nil];
}
%end
