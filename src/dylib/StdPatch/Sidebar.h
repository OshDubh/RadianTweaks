#import <AppKit/AppKit.h>

// Picks from the menus of Radian's sidebar without showing them, so Radian does the work itself. A row is what
// -[RTBrowserWindow rowOf:] gives.

/// Clicks it: shows a tab, or opens or closes a folder.
BOOL RTClickRow(NSView *row);

/// A tab's menu, without showing it.
NSMenu *RTMenuForTab(NSView *row);
/// Picks from a tab's menu. `title` can be the start of it. NO if it isn't there or is off.
BOOL RTPickForTab(NSView *row, NSString *title);
/// Picks from the submenu that starts with `title`. It has to have exactly these titles, so the right one is picked
/// even when two are called the same.
BOOL RTPickFromListForTab(NSView *row, NSString *title, NSArray<NSString *> *titles, NSUInteger index);
/// Renames a tab in its row. An empty name gives it the page's title again.
BOOL RTRenameTab(NSView *row, NSString *name);

// Radian has a panel for a folder instead of a menu, and also shows it for a new one.

/// Keeps panels that open from now on out of sight, until this is called with NO.
void RTHideFolderPanels(BOOL hide);
/// If one opened since then and still is.
BOOL RTFolderPanelOpen(void);
/// If one is on its way out. Radian doesn't open another until it's gone.
BOOL RTFolderPanelClosing(void);
/// Names the folder it's for if there is a name, and closes it.
void RTCloseFolderPanel(NSString *name);

BOOL RTPickForFolder(NSView *row, NSString *title);
/// The same, for something that opens a menu when there's more than one thing to pick. `titles` is what's in it.
BOOL RTPickFromListForFolder(NSView *row, NSString *title, NSArray<NSString *> *titles, NSUInteger index);
BOOL RTRenameFolder(NSView *row, NSString *name);
