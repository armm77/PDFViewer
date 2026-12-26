/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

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

/** Lays the pages out. When it is the document already shown, the place where
 *  the user was reading is kept, whatever the new zoom or size. */
- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom;
- (void)scrollToPageIndex:(NSInteger)index;
- (NSInteger)currentPageIndex;

/**
 * Sets search highlight overlays.
 * @param results  Array of NSDictionary {@"page": NSNumber, @"rect": NSValue(NSRect)}
 *                 with the rectangles in points (zoom 1) from the top left of the page
 * @param index    Index into results of the active match (-1 = none)
 */
- (void)setSearchResults:(NSArray *)results activeIndex:(NSInteger)index;
- (void)scrollActiveSearchResultToVisible;
- (void)clearHighlightsAndSelection;
- (NSInteger)pageIndexForPoint:(NSPoint)point pageRect:(NSRect *)outPageRect;
- (NSInteger)selectionPageIndex;
- (NSRect)selectionRectInPageCoords;
- (void)scrollSelectionToVisible;

/** What the view adds around the pages: the space at both sides, and above and
 *  below one page. The Fit modes must leave it out. */
+ (NSSize)pageMargins;

@end
