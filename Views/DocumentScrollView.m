/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "DocumentScrollView.h"

@implementation DocumentScrollView

- (NSSize)areaWithVerticalScroller:(BOOL)vertical
                horizontalScroller:(BOOL)horizontal
{
    return [NSScrollView contentSizeForFrameSize:[self frame].size
                           hasHorizontalScroller:horizontal
                             hasVerticalScroller:vertical
                                      borderType:[self borderType]];
}

- (void)showScrollersForDocumentSize:(NSSize)size
{
    const CGFloat eps = 1.0;   /* rounding is not worth a scroller */

    BOOL needV = size.height >
        [self areaWithVerticalScroller:NO horizontalScroller:NO].height + eps;
    BOOL needH = size.width >
        [self areaWithVerticalScroller:needV horizontalScroller:NO].width + eps;
    if (needH && !needV) {
        /* The horizontal one takes some height */
        needV = size.height >
            [self areaWithVerticalScroller:NO horizontalScroller:YES].height + eps;
    }

    if ([self hasVerticalScroller]   != needV) [self setHasVerticalScroller:needV];
    if ([self hasHorizontalScroller] != needH) [self setHasHorizontalScroller:needH];
}

@end
