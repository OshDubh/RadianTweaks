#import "StdPatch/StdPatch.h"
#import "RadianTweaks-Swift.h"
#import <dlfcn.h>
#import <objc/runtime.h>

// Arc's Capture: click or drag over part of a page, draw on it, then copy, save or share it.

static NSMenuItem *sItem;

@interface RTCaptureMenu : NSObject <NSMenuItemValidation>
@end
@implementation RTCaptureMenu
- (void)capture:(id)sender { [RTCapture toggle]; }
- (BOOL)validateMenuItem:(NSMenuItem *)item { return RTCapture.isPossible; }
@end

/// At the end of the menu with Print.
static void PlaceItem(BOOL on) {
    if (!on) return [sItem.menu removeItem:sItem];
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        BOOL prints = NO;
        for (NSMenuItem *item in top.submenu.itemArray) prints |= [item.keyEquivalent isEqual:@"p"] && item.keyEquivalentModifierMask == NSEventModifierFlagCommand;
        if (!prints || sItem.menu == top.submenu) continue;
        [sItem.menu removeItem:sItem];
        [top.submenu addItem:sItem];
    }
}

static BOOL Available(void) { return dlsym(RTLD_DEFAULT, "cef_browser_host_get_browser_by_identifier") != NULL; }

static void Install(RTPatch *patch) {
    static RTCaptureMenu *target;
    target = [RTCaptureMenu new];
    sItem = [[NSMenuItem alloc] initWithTitle:@"Capture…" action:@selector(capture:) keyEquivalent:@"2"];
    sItem.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
    sItem.target = target;
    // Before the page and Radian see the key.
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        return patch->on && [RTCapture handleKey:event] ? nil : event;
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *note) { PlaceItem(patch->on); }];
    // Each time a menu opens, SwiftUI first fills it again with only Radian's own items.
    Method fill = class_getInstanceMethod(NSClassFromString(@"SwiftUI.AppKitMainMenuItem"), @selector(menuNeedsUpdate:));
    if (!fill) return RTLog(@"SwiftUI fills menus in another way, so Capture… can be missing from the File menu");
    void (*original)(id, SEL, NSMenu *) = (void *)method_getImplementation(fill);
    method_setImplementation(fill, imp_implementationWithBlock(^(id filler, NSMenu *menu) {
        original(filler, @selector(menuNeedsUpdate:), menu);
        PlaceItem(patch->on);
    }));
}

static void Apply(RTPatch *patch) {
    PlaceItem(patch->on);
    if (!patch->on) [RTCapture closeAll];
}

static NSString *Verify(RTPatch *patch) {
    // Like when they open.
    for (NSMenuItem *top in NSApp.mainMenu.itemArray)
        if ([top.submenu.delegate respondsToSelector:@selector(menuNeedsUpdate:)]) [top.submenu.delegate menuNeedsUpdate:top.submenu];
    return patch->on == (sItem.menu != nil) ? nil : patch->on ? @"it isn’t in the File menu" : @"it’s still in the File menu";
}

RT_PATCH(ScreenshotMarkup) {
    .key = @"screenshotMarkup",
    .order = 126,
    .title = @"Capture and Mark Up",
    .detail = @"Press ⇧⌘2, then click or drag over part of a page. Draw on it, and copy, save or share it.",
    .section = @"Websites",
    .color = RTColorGreen,
    .glyph = @"<path opacity='0.55' d='M8 15V12C8 9.8 9.8 8 12 8H15M29 8H32C34.2 8 36 9.8 36 12V15M15 36H12C9.8 36 8 34.2 8 32V29'/>"
              "<path d='M18 26L30.5 13.5L34.5 17.5L22 30L16.5 31.5Z'/>",
    .available = Available,
    .install = Install,
    .apply = Apply,
    .verify = Verify,
};
