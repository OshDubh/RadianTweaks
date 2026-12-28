#import "StdPatch/Sidebar.h"
#import "StdPatch/StdPatch.h"
#import <objc/runtime.h>

/// The menu Radian would show while this runs, with nothing on screen.
static NSMenu *MenuFrom(void (^open)(void)) {
    __block NSMenu *menu;
    Method context = class_getClassMethod(NSMenu.class, @selector(popUpContextMenu:withEvent:forView:));
    Method positioned = class_getInstanceMethod(NSMenu.class, @selector(popUpMenuPositioningItem:atLocation:inView:));
    IMP mine = imp_implementationWithBlock(^(id type, NSMenu *asked, NSEvent *event, NSView *view) { menu = asked; });
    IMP mine2 = imp_implementationWithBlock(^BOOL(NSMenu *asked, NSMenuItem *item, NSPoint point, NSView *view) {
        menu = asked;
        return NO;
    });
    IMP real = method_setImplementation(context, mine), real2 = method_setImplementation(positioned, mine2);
    @try {
        open();
    } @finally {
        method_setImplementation(context, real);
        method_setImplementation(positioned, real2);
        imp_removeBlock(mine);
        imp_removeBlock(mine2);
    }
    return menu;
}

static void RightClick(NSView *row) {
    NSView *input = RTObject(row, "interaction");
    if (![input isKindOfClass:NSView.class]) return;
    NSPoint middle = [input convertPoint:NSMakePoint(NSMidX(input.bounds), NSMidY(input.bounds)) toView:nil];
    [input rightMouseDown:[NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:middle modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:input.window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1]];
}

static NSMenuItem *Item(NSMenu *menu, NSString *title) {
    for (NSMenuItem *item in menu.itemArray) if ([item.title hasPrefix:title]) return item;
    return nil;
}

static BOOL Pick(NSMenuItem *item) {
    if (!item.enabled || !item.action || ![item.target respondsToSelector:item.action]) return NO;
    ((void (*)(id, SEL, id))[item.target methodForSelector:item.action])(item.target, item.action, item);
    return YES;
}

static BOOL PickFromList(NSMenu *menu, NSArray<NSString *> *titles, NSUInteger index) {
    NSMutableArray<NSMenuItem *> *items = [NSMutableArray array];
    for (NSMenuItem *item in menu.itemArray) if (!item.separatorItem) [items addObject:item];
    return index < titles.count && [[items valueForKey:@"title"] isEqual:titles] && Pick(items[index]);
}

/// Types a name the way someone would, then presses Return.
static void Type(NSText *editor, NSString *name) {
    [editor selectAll:nil];
    [editor insertText:name];
    [editor doCommandBySelector:@selector(insertNewline:)];
}

NSMenu *RTMenuForTab(NSView *row) { return MenuFrom(^{ RightClick(row); }); }
BOOL RTClickRow(NSView *row) { return [RTObject(row, "interaction") accessibilityPerformPress]; }
BOOL RTPickForTab(NSView *row, NSString *title) { return Pick(Item(RTMenuForTab(row), title)); }

BOOL RTPickFromListForTab(NSView *row, NSString *title, NSArray<NSString *> *titles, NSUInteger index) {
    return PickFromList(Item(RTMenuForTab(row), title).submenu, titles, index);
}

BOOL RTRenameTab(NSView *row, NSString *name) {
    NSWindow *window = row.window;
    NSResponder *before = window.firstResponder;
    if (!RTPickForTab(row, @"Rename")) return NO;
    NSResponder *editor = window.firstResponder;
    if (editor == before || ![editor isKindOfClass:NSText.class]) return NO;
    Type((NSText *)editor, name);
    if (window.firstResponder != before) [window makeFirstResponder:before];
    return YES;
}

#pragma mark Folders

static CFRunLoopObserverRef sHider;
static NSHashTable<NSView *> *sBefore;  // panels someone opened themselves

static NSView *Panel(void) {
    for (NSView *panel in RTViews("SavedFolderEditorView")) if (panel.window.visible && ![sBefore containsObject:panel]) return panel;
    return nil;
}

static BOOL (*sCanBeKey)(NSWindow *, SEL);
/// One that nobody sees mustn't take the keyboard from someone who's typing.
static BOOL CanBeKey(NSWindow *self, SEL _cmd) { return !sHider && sCanBeKey(self, _cmd); }

void RTHideFolderPanels(BOOL hide) {
    if (hide == (sHider != NULL)) return;
    if (!sCanBeKey) sCanBeKey = (void *)RTHook(RTRadianPopover, @selector(canBecomeKeyWindow), (IMP)CanBeKey);
    if (!hide) {
        CFRunLoopObserverInvalidate(sHider);
        CFRelease(sHider);
        sHider = NULL;
        sBefore = nil;
        return;
    }
    sBefore = nil;
    NSHashTable *before = [NSHashTable weakObjectsHashTable];
    for (NSView *panel in RTViews("SavedFolderEditorView")) if (panel.window.visible) [before addObject:panel];
    sBefore = before;
    // Just before macOS draws what changed.
    sHider = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting, YES, 0, ^(CFRunLoopObserverRef observer, CFRunLoopActivity activity) { Panel().window.alphaValue = 0; });
    CFRunLoopAddObserver(CFRunLoopGetMain(), sHider, kCFRunLoopCommonModes);
}

BOOL RTFolderPanelOpen(void) { return Panel() != nil; }

static __weak NSView *sClosing;
BOOL RTFolderPanelClosing(void) { return sClosing.window.visible; }

void RTCloseFolderPanel(NSString *name) {
    NSView *panel = Panel();
    NSTextField *field = RTObject(panel, "nameField");
    if (![field isKindOfClass:NSTextField.class]) return;
    sClosing = panel;
    panel.window.alphaValue = 0;
    if (!field.currentEditor) [field.window makeFirstResponder:field];
    if (name) Type(field.currentEditor, name);
    else [field.currentEditor doCommandBySelector:@selector(cancelOperation:)];
}

/// Opens the folder's panel for as long as `use` runs.
static BOOL UsePanel(NSView *row, BOOL (^use)(NSView *panel)) {
    NSWindow *key = NSApp.keyWindow;
    if (Panel()) RTCloseFolderPanel(nil);
    RightClick(row);
    NSView *panel = Panel();
    if (!panel) return NO;
    panel.window.alphaValue = 0;
    sClosing = panel;
    BOOL used = use(panel);
    if (Panel() == panel) RTCloseFolderPanel(nil);
    if (key != NSApp.keyWindow) [key makeKeyWindow];
    return used;
}

static id Button(NSView *panel, NSString *title) {
    for (id child in panel.accessibilityChildren) if (![child isKindOfClass:NSView.class] && [[child accessibilityLabel] hasPrefix:title]) return child;
    return nil;
}

BOOL RTPickForFolder(NSView *row, NSString *title) {
    return UsePanel(row, ^BOOL(NSView *panel) { return [Button(panel, title) accessibilityPerformPress]; });
}

BOOL RTPickFromListForFolder(NSView *row, NSString *title, NSArray<NSString *> *titles, NSUInteger index) {
    if (titles.count == 1) return RTPickForFolder(row, title);
    return UsePanel(row, ^BOOL(NSView *panel) { return PickFromList(MenuFrom(^{ [Button(panel, title) accessibilityPerformPress]; }), titles, index); });
}

BOOL RTRenameFolder(NSView *row, NSString *name) {
    return UsePanel(row, ^BOOL(NSView *panel) {
        RTCloseFolderPanel(name);
        return YES;
    });
}
