#import "Patches/ScreenshotMarkup/Picture.h"
#import "StdPatch/CEF.h"

// One at a time: a new one takes the place of one that's still waiting.
static NSMutableDictionary<NSNumber *, void (^)(NSDictionary *)> *sWaiting;
static RTCounted *sRegistration;

static void Result(RTObserver *observer, RTCounted *browser, int message, int success, const void *json, size_t length) {
    void (^done)(NSDictionary *) = sWaiting[@(message)];
    if (done) {
        [sWaiting removeObjectForKey:@(message)];
        id result = success && json ? [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytesNoCopy:(void *)json length:length freeWhenDone:NO] options:0 error:nil] : nil;
        done([result isKindOfClass:NSDictionary.class] ? result : nil);
    }
    RTRelease(browser);
}

static RTObserver sObserver = { .result = Result };

static NSNumber *Send(int browser, NSString *method, NSDictionary *parameters, void (^done)(NSDictionary *result)) {
    static int last = 1 << 27;  // far from the numbers others use
    NSNumber *number = @(++last);
    sWaiting[number] = done;
    NSData *json = [NSJSONSerialization dataWithJSONObject:@{ @"id" : number, @"method" : method, @"params" : parameters } options:0 error:nil];
    if (!RTBrowserSend(browser, json) && sWaiting[number]) {
        [sWaiting removeObjectForKey:number];
        done(nil);
    }
    return number;
}

// Leaves out what's behind something else, like the page below a dialog, and words in the middle of a text.
static NSString *const kParts =
    @"(() => {"
     "  const places = [], seen = new Set(), { offsetLeft, offsetTop, width, height } = visualViewport;"
     "  const look = (root) => {"
     "    for (const each of root.querySelectorAll('*')) {"
     "      if (places.length >= 12000) return;"
     "      if (each.shadowRoot) look(each.shadowRoot);"
     "      const box = each.getBoundingClientRect();"
     "      const left = Math.max(box.left, offsetLeft), top = Math.max(box.top, offsetTop);"
     "      const right = Math.min(box.right, offsetLeft + width), bottom = Math.min(box.bottom, offsetTop + height);"
     "      if (right - left < 24 || bottom - top < 16) continue;"
     "      const key = [left, top, right, bottom].map(Math.round).join();"
     "      if (seen.has(key)) continue;"
     "      const hit = root.elementFromPoint((left + right) / 2, (top + bottom) / 2);"
     "      if (!hit || !each.contains(hit)) continue;"
     "      if (getComputedStyle(each).display === 'inline' && !each.matches('img, svg, video, canvas, iframe')) continue;"
     "      seen.add(key);"
     "      places.push((left - offsetLeft) / width, (top - offsetTop) / height, (right - left) / width, (bottom - top) / height);"
     "    }"
     "  };"
     "  look(document);"
     "  return places;"
     "})()";

void RTTakePicture(NSView *container, void (^done)(NSData *), void (^parts)(NSArray<NSNumber *> *)) {
    sWaiting = [NSMutableDictionary dictionary];
    __block int browser = 0;
    [RTBrowsers() enumerateIndexesUsingBlock:^(NSUInteger each, BOOL *stop) {
        if (RTBrowserView((int)each).superview == container) browser = (int)each, *stop = YES;
    }];
    if (!browser) return done(nil);
    RTRelease(sRegistration);
    sObserver.base = RTObserverBase;
    sRegistration = RTBrowserObserve(browser, &sObserver);
    NSNumber *picture = Send(browser, @"Page.captureScreenshot", @{ @"format" : @"png", @"optimizeForSpeed" : @YES }, ^(NSDictionary *result) {
        NSString *data = result[@"data"];
        done([data isKindOfClass:NSString.class] ? [[NSData alloc] initWithBase64EncodedString:data options:0] : nil);
    });
    Send(browser, @"Runtime.evaluate", @{ @"expression" : kParts, @"returnByValue" : @YES }, ^(NSDictionary *result) {
        // The page's own process says this, so it can be anything.
        NSArray *places = result[@"exceptionDetails"] ? nil : result[@"result"][@"value"];
        if (![places isKindOfClass:NSArray.class] || places.count % 4) return;
        for (id place in places) if (![place isKindOfClass:NSNumber.class]) return;
        parts(places);
    });
    // A page that hangs never draws.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        void (^late)(NSDictionary *) = sWaiting[picture];
        [sWaiting removeObjectForKey:picture];
        if (late) late(nil);
    });
}
