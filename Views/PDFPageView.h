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
 */
@interface CenteredClipView : NSClipView
{
    BOOL _inCenter;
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
- (void)pageView:(id)pageView didSelectRect:(NSRect)rect;
@end

@interface PDFPageView : NSView
{
@private
    NSImage        *_pageImage;
    NSArray        *_highlights;
    NSInteger       _activeHighlightIndex;
    NSRect          _selectionRect;
    BOOL            _isDragging;
    NSPoint         _dragStart;
}

@property (nonatomic, weak) id<PDFPageViewDelegate> delegate;
@property (nonatomic, readonly) NSImage *pageImage;

- (void)setPageImage:(NSImage *)image;
- (void)setHighlights:(NSArray *)highlights activeIndex:(NSInteger)index;
- (void)scrollActiveHighlightToVisible;
- (void)clearHighlightsAndSelection;

@end
