/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFViewerKeys.h"

BOOL
PDFViewerHandleKey(NSEvent *event, NSView *view)
{
    NSUInteger flags = [event modifierFlags] &
                       (NSCommandKeyMask | NSShiftKeyMask |
                        NSControlKeyMask | NSAlternateKeyMask);
    NSString  *chars = [event charactersIgnoringModifiers];
    unichar    ch    = ([chars length] > 0) ? [chars characterAtIndex:0] : 0;
    SEL        action = NULL;

    if (flags == 0) {
        switch (ch) {
            case NSLeftArrowFunctionKey:
            case NSUpArrowFunctionKey:
            case NSPageUpFunctionKey:    action = @selector(goToPreviousPage:); break;
            case NSRightArrowFunctionKey:
            case NSDownArrowFunctionKey:
            case NSPageDownFunctionKey:  action = @selector(goToNextPage:);     break;
            case NSHomeFunctionKey:      action = @selector(goToFirstPage:);    break;
            case NSEndFunctionKey:       action = @selector(goToLastPage:);     break;
        }
    } else if ((flags & ~NSShiftKeyMask) == NSCommandKeyMask) {
        /* By what they write and not by key code, which is not the same in all
         * keyboards. Shift is let through because '+' may need it. */
        switch (ch) {
            case '+':
            case '=': action = @selector(zoomIn:);    break;
            case '-': action = @selector(zoomOut:);   break;
            case '0': action = @selector(zoomReset:); break;
        }
    }

    return action != NULL && [NSApp sendAction:action to:nil from:view];
}
