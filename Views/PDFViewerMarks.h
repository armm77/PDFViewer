/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/** What Single Page and Continuous mark over the pages, the same in both. */

/** A match of the search; @a active is the one the user is at. */
extern void PDFViewerMarkMatch(NSRect rect, BOOL active);

/** The area selected with the mouse. */
extern void PDFViewerMarkSelection(NSRect rect);

/** The rectangle with these two opposite corners. */
extern NSRect PDFViewerRectBetween(NSPoint a, NSPoint b);

/** YES when a drag is too short to be a selection. */
extern BOOL PDFViewerIsClick(NSRect dragged);
