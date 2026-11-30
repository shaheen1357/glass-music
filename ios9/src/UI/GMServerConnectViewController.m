#import "GMServerConnectViewController.h"
#import "GMApp.h"
#import "GMSubsonicClient.h"

@implementation GMServerConnectViewController {
    UITextField *_url, *_user, *_pass;
    UILabel *_status;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Connect to Server";
    self.view.backgroundColor = [UIColor whiteColor];

    _url  = [self fieldPlaceholder:@"http://host:4533"];
    _url.keyboardType = UIKeyboardTypeURL;
    _url.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _url.autocorrectionType = UITextAutocorrectionTypeNo;
    _url.text = [GMApp shared].serverURLString;

    _user = [self fieldPlaceholder:@"username"];
    _user.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _user.autocorrectionType = UITextAutocorrectionTypeNo;
    _user.text = [GMApp shared].username;

    _pass = [self fieldPlaceholder:@"password"];
    _pass.secureTextEntry = YES;

    UIButton *connect = [UIButton buttonWithType:UIButtonTypeSystem];
    [connect setTitle:@"Connect" forState:UIControlStateNormal];
    connect.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    [connect addTarget:self action:@selector(connect) forControlEvents:UIControlEventTouchUpInside];

    _status = [[UILabel alloc] init];
    _status.numberOfLines = 0; _status.textAlignment = NSTextAlignmentCenter;
    _status.font = [UIFont systemFontOfSize:14]; _status.textColor = [UIColor grayColor];

    NSArray *rows = @[_url, _user, _pass, connect, _status];
    CGFloat y = 92, w = self.view.bounds.size.width - 40;
    for (UIView *v in rows) {
        v.frame = CGRectMake(20, y, w, (v == _status) ? 60 : 44);
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        if ([v isKindOfClass:[UITextField class]]) {
            UIView *line = [[UIView alloc] initWithFrame:CGRectMake(20, y + 44, w, 0.5)];
            line.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1];
            line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [self.view addSubview:line];
        }
        [self.view addSubview:v];
        y += (v == _status) ? 64 : 60;
    }
}

- (UITextField *)fieldPlaceholder:(NSString *)ph {
    UITextField *f = [[UITextField alloc] init];
    f.placeholder = ph; f.font = [UIFont systemFontOfSize:17];
    f.clearButtonMode = UITextFieldViewModeWhileEditing;
    return f;
}

- (void)connect {
    [self.view endEditing:YES];
    _status.text = @"Connecting…"; _status.textColor = [UIColor grayColor];
    [[GMApp shared] configureServer:_url.text username:_user.text password:_pass.text];
    GMSubsonicClient *client = [GMApp shared].client;
    if (!client) { _status.text = @"Fill in the server address and username."; return; }
    __weak typeof(self) ws = self;
    [client ping:^(NSError *error) {
        __strong typeof(ws) s = ws; if (!s) return;
        if (error) { s->_status.textColor = [UIColor colorWithRed:0.8 green:0.1 blue:0.1 alpha:1];
                     s->_status.text = [NSString stringWithFormat:@"Couldn't connect: %@", error.localizedDescription]; }
        else { s->_status.textColor = [UIColor colorWithRed:0.1 green:0.6 blue:0.2 alpha:1];
               s->_status.text = @"Connected. Loading your library…";
               [s.navigationController popViewControllerAnimated:YES]; }
    }];
}

@end
