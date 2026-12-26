/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPageView.h"
#import "PDFViewerKeys.h"
#import "PDFViewerMarks.h"

@implementation CenteredClipView

- (NSPoint)constrainScrollPoint:(NSPoint)proposed
{
    NSView *doc = [self documentView];
    if (doc == nil) return [super constrainScrollPoint:proposed];

    NSRect docFrame   = [doc frame];
    NSRect clipBounds = [self bounds];
    NSPoint origin    = proposed;

    if (docFrame.size.width < clipBounds.size.width) {
        origin.x = -floor((clipBounds.size.width  - docFrame.size.width)  / 2.0);
    }
    if (docFrame.size.height < clipBounds.size.height) {
        origin.y = -floor((clipBounds.size.height - docFrame.size.height) / 2.0);
    }

    return [super constrainScrollPoint:origin];
}

- (void)_centerDocumentView
{
    if (_inCenter) return;
    _inCenter = YES;
    NSPoint origin = [self constrainScrollPoint:[self bounds].origin];
    [self scrollToPoint:origin];
    _inCenter = NO;
}

- (BOOL)isFlipped { return YES; }

@end

@implementation PDFPageView

/* ── Public API ── */

- (NSImage *)pageImage { return _pageImage; }

- (void)setPageImage:(NSImage *)image
{
    _pageImage = image;

    /* Do NOT clear highlights here — search results must survive
     * page re-renders (zoom change, navigation during find).
     * Highlights are cleared explicitly via clearSearch: and mouseDown:. */
    _selectionRect = NSZeroRect;
    _isDragging    = NO;

    if (image != nil) {
        [self setFrameSize:[image size]];
    } else {
        [self setFrameSize:NSMakeSize(0.0, 0.0)];
    }

    /* Tell the enclosing CenteredClipView to re-centre */
    NSClipView *cv = (NSClipView *)[[self enclosingScrollView] contentView];
    if ([cv respondsToSelector:@selector(_centerDocumentView)]) {
        [(CenteredClipView *)cv _centerDocumentView];
    }

    [self setNeedsDisplay:YES];
}

- (void)setHighlights:(NSArray *)highlights activeIndex:(NSInteger)index
{
    _highlights = highlights;
    _activeHighlightIndex = index;
    /* Clear any drag selection when new highlights arrive */
    _selectionRect = NSZeroRect;
    _isDragging    = NO;
    [self setNeedsDisplay:YES];
}

- (void)scrollActiveHighlightToVisible
{
    if (_highlights == nil ||
        _activeHighlightIndex < 0 ||
        _activeHighlightIndex >= (NSInteger)[_highlights count]) {
        return;
    }

    NSRect r = [[_highlights objectAtIndex:(NSUInteger)_activeHighlightIndex]
                    rectValue];

    /* Add padding so the highlight is not right at the scroll edge */
    NSRect padded = NSInsetRect(r, -20.0, -20.0);
    [self scrollRectToVisible:padded];
}

- (void)clearHighlightsAndSelection
{
    _highlights = nil;
    _activeHighlightIndex = -1;
    _selectionRect        = NSZeroRect;
    _isDragging           = NO;
    [self setNeedsDisplay:YES];
}

- (NSRect)selectionRect { return _selectionRect; }

- (void)setSelectionRect:(NSRect)rect
{
    _selectionRect = rect;
    [self setNeedsDisplay:YES];
}

- (void)scrollSelectionToVisible
{
    [self scrollRectToVisible:NSInsetRect(_selectionRect, -20.0, -20.0)];
}

/* ── NSView overrides ── */

- (BOOL)isFlipped  { return YES; }
- (BOOL)isOpaque   { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

- (void)keyDown:(NSEvent *)event
{
    if (!PDFViewerHandleKey(event, self)) [super keyDown:event];
}

- (void)drawRect:(NSRect)dirtyRect
{
    /* 1. White background */
    [[NSColor whiteColor] setFill];
    NSRectFill(dirtyRect);

    /* 2. Page image */
    if (_pageImage != nil) {
        NSRect destRect = NSMakeRect(
            0.0, 0.0,
            [_pageImage size].width,
            [_pageImage size].height);
        [_pageImage drawInRect:destRect
                      fromRect:NSZeroRect
                     operation:NSCompositeSourceOver
                      fraction:1.0];
    }

    /* 3. Search highlights */
    if (_highlights != nil) {
        NSInteger count = (NSInteger)[_highlights count];

        for (NSInteger i = 0; i < count; i++) {
            NSRect r = [[_highlights objectAtIndex:(NSUInteger)i] rectValue];

            PDFViewerMarkMatch(r, i == _activeHighlightIndex);
        }
    }

    /* 4. Text selection overlay */
    if (!NSIsEmptyRect(_selectionRect)) {
        PDFViewerMarkSelection(_selectionRect);
    }
}

/* ── Mouse events — text selection drag ── */

- (void)mouseDown:(NSEvent *)event
{
    NSPoint loc = [self convertPoint:[event locationInWindow] fromView:nil];
    _dragStart     = loc;
    _selectionRect = NSZeroRect;
    _isDragging    = YES;

    /* Clear previous highlights when starting a new selection */
    _highlights = nil;
    _activeHighlightIndex = -1;

    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event
{
    if (!_isDragging) {
        return;
    }

    NSPoint loc = [self convertPoint:[event locationInWindow] fromView:nil];

    _selectionRect = PDFViewerRectBetween(_dragStart, loc);
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_isDragging) {
        return;
    }

    _isDragging = NO;

    if (PDFViewerIsClick(_selectionRect)) {
        _selectionRect = NSZeroRect;
    }
    [self setNeedsDisplay:YES];
}

@end
