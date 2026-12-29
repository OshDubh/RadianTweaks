#import "StdPatch/TabList.h"

static void Apply(RTPatch *patch) { RTLowerAddTab(patch->on); }
static NSString *Verify(RTPatch *patch) { return RTVerifyAddTab(); }

RT_PATCH(LowerAddTabButton) {
    .key = @"lowerAddTabButton",
    .order = 15,
    .title = @"Add Tab Button at the Bottom",
    .section = @"Sidebar",
    .pointlessWith = @"hideAddTabButton",
    .color = RTColorBlue,
    .glyph = @"<path stroke-width='6' opacity='0.55' d='M11 11H33M11 20H33'/><path d='M22 26.5V37.5M16.5 32H27.5'/>",
    .classes = RTTabListClasses,
    .apply = Apply,
    .verify = Verify,
};
