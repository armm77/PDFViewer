/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * CenteredClipView
 * Keeps its document view centred when smaller than the visible area.
 * Use as the contentView of NSScrollView instead of the default NSClipView.
 */
@interface CenteredClipView : NSClipView
{
    BOOL _inCenter;   /* re-entrancy guard for _centerDocumentView */
}
- (void)_centerDocumentView;
@end

/**
 * PDFPageView
 *
 * Displays a pre-rendered NSImage of a PDF page and supports:
 *  - Search highlight overlays (yellow, semi-transparent).
 *  - Active match highlight (orange).
 *  - Mouse drag text selection with a blue overlay.
 *
 * Coordinate system: flipped (Y=0 at top) to match PDF convention.
 *
 * The delegate receives copy and selection-change notifications.
 */
@protocol PDFPageViewDelegate <NSObject>
@optional
/** Called when the user finishes a drag-selection. */
- (void)pageView:(id)pageView didSelectRect:(NSRect)rect;
@end

@interface PDFPageView : NSView
{
@private
    NSImage        *_pageImage;

    /* Search highlights: NSArray of NSValue(NSRect) */
    NSArray        *_highlights;

    /* Index into _highlights for the currently active match (-1 = none) */
    NSInteger       _activeHighlightIndex;

    /* Text selection drag state */
    NSRect          _selectionRect;
    BOOL            _isDragging;
    NSPoint         _dragStart;
}

@property (nonatomic, weak) id<PDFPageViewDelegate> delegate;
@property (nonatomic, readonly) NSImage *pageImage;

/**
 * Sets the image to display and resizes the view to match.
 * Pass nil to clear the view.
 */
- (void)setPageImage:(NSImage *)image;

/**
 * Sets the search highlight rectangles (NSArray of NSValue/NSRect).
 * Pass nil or empty array to clear highlights.
 */
- (void)setHighlights:(NSArray *)highlights activeIndex:(NSInteger)index;

/**
 * Scrolls the active highlight into the visible area of the
 * enclosing NSScrollView.
 */
- (void)scrollActiveHighlightToVisible;

/** Clears all highlights and the current selection. */
- (void)clearHighlightsAndSelection;

@end
