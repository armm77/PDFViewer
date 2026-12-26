/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * DocumentScrollView
 *
 * A scroll view that shows only the scrollers its document needs, but does not
 * use autohidesScrollers: in GNUstep, when the document is about as big as the
 * visible area, that one shows and hides the scrollers in turns, each change
 * causing the next, until the stack is exhausted (SIGSEGV).
 *
 * Here they are decided once, from the size of the document, which has to be
 * told before the document view is resized.
 */
@interface DocumentScrollView : NSScrollView

/** Room for a document with those scrollers, whatever is visible now. */
- (NSSize)areaWithVerticalScroller:(BOOL)vertical
                horizontalScroller:(BOOL)horizontal;

- (void)showScrollersForDocumentSize:(NSSize)size;

@end
