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

- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom;
- (void)scrollToPageIndex:(NSInteger)index;
- (NSInteger)currentPageIndex;

/**
 * Sets search highlight overlays.
 * @param results  Array of NSDictionary {@"page": NSNumber, @"rect": NSValue(NSRect)}
 * @param index    Index into results of the active match (-1 = none)
 */
- (void)setSearchResults:(NSArray *)results activeIndex:(NSInteger)index;

/** Scrolls the active search match into the visible area. */
- (void)scrollActiveSearchResultToVisible;

/** Clears all search highlights and the current text selection. */
- (void)clearHighlightsAndSelection;

/**
 * Returns the page index and rect (in page coordinates at current zoom)
 * for the given point in view coordinates.
 * Returns NSNotFound if point does not hit any page.
 */
- (NSInteger)pageIndexForPoint:(NSPoint)point pageRect:(NSRect *)outPageRect;

/**
 * Returns the page index of the current text selection, or -1 if none.
 */
- (NSInteger)selectionPageIndex;

/**
 * Returns the selection rect in page-local coordinates at the current zoom.
 * Returns NSZeroRect if no selection is active.
 */
- (NSRect)selectionRectInPageCoords;

@end
