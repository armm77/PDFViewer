/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFViewerMarks.h"

void
PDFViewerMarkMatch(NSRect rect, BOOL active)
{
    /* Yellow, and orange for the active one */
    [[NSColor colorWithDeviceRed:1.0
                           green:(active ? 0.55 : 0.90)
                            blue:0.0
                           alpha:(active ? 0.55 : 0.40)] setFill];
    NSRectFillUsingOperation(rect, NSCompositeSourceOver);
}

void
PDFViewerMarkSelection(NSRect rect)
{
    NSColor *blue = [NSColor colorWithDeviceRed:0.20 green:0.50 blue:1.0 alpha:0.30];
    [blue setFill];
    NSRectFillUsingOperation(rect, NSCompositeSourceOver);
    [[blue colorWithAlphaComponent:0.70] setStroke];
    NSFrameRect(rect);
}

NSRect
PDFViewerRectBetween(NSPoint a, NSPoint b)
{
    return NSMakeRect(MIN(a.x, b.x), MIN(a.y, b.y),
                      fabs(a.x - b.x), fabs(a.y - b.y));
}

BOOL
PDFViewerIsClick(NSRect dragged)
{
    return NSWidth(dragged) < 4.0 || NSHeight(dragged) < 4.0;
}
