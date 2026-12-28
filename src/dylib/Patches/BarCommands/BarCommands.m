#import "StdPatch/StdPatch.h"
#import "RadianTweaks-Swift.h"

// Arc's actions: what's in the menus can be typed in the command bar.

static void (*sLayoutRow)(NSView *, SEL), (*sLayoutBar)(NSView *, SEL), (*sLayoutChip)(NSView *, SEL);
static BOOL (*sDoCommand)(NSObject *, SEL, NSControl *, NSTextView *, SEL);

static void LayoutRow(NSView *self, SEL _cmd) { [RTBarCommands layOut:self :^{ sLayoutRow(self, _cmd); }]; }
static void LayoutBar(NSView *self, SEL _cmd) { [RTBarCommands layOutBar:self :^{ sLayoutBar(self, _cmd); }]; }
static void LayoutChip(NSView *self, SEL _cmd) { [RTBarCommands layOutChip:self :^{ sLayoutChip(self, _cmd); }]; }

static BOOL DoCommand(NSObject *self, SEL _cmd, NSControl *control, NSTextView *editor, SEL command) {
    if (command == @selector(insertTab:) && [RTBarCommands tabIn:editor]) return YES;
    if (command == @selector(insertNewline:) && [RTBarCommands returnIn:editor]) return YES;
    if (command == @selector(moveDown:) && [RTBarCommands moveBy:1 in:editor]) return YES;
    if (command == @selector(moveUp:) && [RTBarCommands moveBy:-1 in:editor]) return YES;
    return sDoCommand(self, _cmd, control, editor, command);
}

static BOOL Available(void) { return RTPage.isSupported && RTBarCommands.isPossible; }

static void Install(RTPatch *patch) {
    sLayoutRow = (void *)RTHook(RTRadianResultRow, @selector(layout), (IMP)LayoutRow);
    sLayoutBar = (void *)RTHook(RTRadianSearchField, @selector(layout), (IMP)LayoutBar);
    sLayoutChip = (void *)RTHook(RTRadianSearchChip, @selector(layout), (IMP)LayoutChip);
    sDoCommand = (void *)RTHook(RTRadianFieldCoordinator, @selector(control:textView:doCommandBySelector:), (IMP)DoCommand);
    // Radian scrolls the page behind the bar.
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskScrollWheel handler:^NSEvent *(NSEvent *event) { return [RTBarCommands scroll:event] ? nil : event; }];
}

static void Apply(RTPatch *patch) {
    RTBarCommands.isOn = patch->on;
    [RTPage redraw];
    for (NSView *bar in RTViews(RTRadianSearchField)) bar.needsLayout = YES;
    for (NSView *chip in RTViews(RTRadianSearchChip)) chip.needsLayout = YES;
    for (NSView *row in RTViews(RTRadianResultRow)) row.needsLayout = YES;
}

static NSString *Verify(RTPatch *patch) { return patch->on ? [RTBarCommands problem] : nil; }

RT_PATCH(BarCommands) {
    .key = @"barCommands",
    .order = 35,
    .title = @"Menu Commands in the Command Bar",
    .detail = @"Type what’s in a menu, like Pin Tab or New Window, and press Return. Website searches look like Arc’s too.",
    .section = @"Command Bar",
    .color = RTColorPink,
    .glyph = @"<rect opacity='0.55' x='7' y='10' width='30' height='24' rx='6'/><path d='M14 18L18 22L14 26M22 26H30'/>",
    .classes = RTClasses(RTRadianCommandBar, RTRadianCommandBarOverlay, RTRadianSearchField, RTRadianSearchChip, RTRadianResultRow, RTRadianFieldCoordinator),
    .available = Available,
    .install = Install,
    .apply = Apply,
    .verify = Verify,
};
