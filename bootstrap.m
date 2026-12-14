#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// dylib 的入口：dyld 阶段只挂观察者，不碰 UI。
// 为什么不在构造器里直接起窗口：那一刻 UIApplication 还没建好，
// 直接访问 UIApplication.shared 会拿到空实例。等 didFinishLaunching 通知最稳。
extern void zd_gate_boot(void);

__attribute__((constructor)) static void zd_gate_ctor(void) {
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    zd_gate_boot();
                }];
}
