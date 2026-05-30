/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class PDFDocument;

/**
 * PDFContinuousView
 *
 * Stacks all PDF pages vertically with 16 px gaps between them.
 * Each page is rendered at the current zoom factor.
 * Pages are centred horizontally inside the clip view via
 * CenteredClipView (same as single-page mode).
 *
 * Usage:
 *   [scrollView setDocumentView:continuousView];
 *   [continuousView loadDocument:doc zoomFactor:1.0];
 */
@interface PDFContinuousView : NSView

/**
 * Lays out and renders all pages of @a document at @a zoomFactor.
 * Call again whenever the zoom changes.
 */
- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom;

/**
 * Scrolls the given zero-based page index into the visible area.
 */
- (void)scrollToPageIndex:(NSInteger)index;

/**
 * Returns the zero-based index of the page that is most visible
 * in the current scroll position.
 */
- (NSInteger)currentPageIndex;

@end
