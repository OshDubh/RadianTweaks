#import <AppKit/AppKit.h>

/// A picture of what a page shows, given by the view that holds the page. `parts` gets the places of the page's visible
/// elements: x, y, width and height of each, as fractions of the picture. That can be before or after `done`, and it
/// isn't called for pages that don't answer. `done` always is, with nil if there's no picture.
void RTTakePicture(NSView *_Nonnull container, void (^_Nonnull done)(NSData *_Nullable png), void (^_Nonnull parts)(NSArray<NSNumber *> *_Nonnull places));
