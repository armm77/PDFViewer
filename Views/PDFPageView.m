/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPageView.h"
#import "../Application/PDFViewerController.h"

/* ── CenteredClipView ─────────────────────────────────────────────────
 * Keeps the document view centred when smaller than the visible area.
 */
@implementation CenteredClipView

/*
 * The correct way to centre in NSClipView is to adjust the clip view's
 * own bounds origin — not the document view's frameOrigin.
 * GNUstep resets the document view's frameOrigin on every scroll event,
 * so moving it directly has no lasting effect.
 *
 * By overriding constrainScrollPoint: we ensure that when the document
 * is smaller than the clip view, the "scroll origin" is forced to the
 * negative offset that centres the document visually.
 */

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

/*
 * Called when the clip view or its document changes size.
 * Force a re-centre by scrolling to the current bounds origin —
 * this triggers constrainScrollPoint: which applies the centring.
 */
- (void)_centerDocumentView
{
    NSPoint origin = [self constrainScrollPoint:[self bounds].origin];
    [self scrollToPoint:origin];
    [[self enclosingScrollView] reflectScrolledClipView:self];
}

- (void)setFrame:(NSRect)frame
{
    [super setFrame:frame];
    [self _centerDocumentView];
}

- (void)setFrameSize:(NSSize)size
{
    [super setFrameSize:size];
    [self _centerDocumentView];
}

- (BOOL)isFlipped { return YES; }

@end

/* Highlight colors */
static NSColor *HighlightColor(void)
{
    /* Semi-transparent yellow — search matches */
    return [NSColor colorWithDeviceRed:1.0 green:0.9 blue:0.0 alpha:0.40];
}

static NSColor *ActiveHighlightColor(void)
{
    /* Semi-transparent orange — current match */
    return [NSColor colorWithDeviceRed:1.0 green:0.55 blue:0.0 alpha:0.55];
}

static NSColor *SelectionColor(void)
{
    /* Semi-transparent blue — text selection drag */
    return [NSColor colorWithDeviceRed:0.20 green:0.50 blue:1.0 alpha:0.30];
}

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

/* ── NSView overrides ── */

- (BOOL)isFlipped  { return YES; }
- (BOOL)isOpaque   { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

- (void)keyDown:(NSEvent *)event
{
    NSUInteger flags    = [event modifierFlags] &
                          (NSCommandKeyMask | NSShiftKeyMask |
                           NSControlKeyMask | NSAlternateKeyMask);
    NSString  *chars    = [event charactersIgnoringModifiers];
    unichar    ch       = ([chars length] > 0) ? [chars characterAtIndex:0] : 0;
    unsigned short code = [event keyCode];

    BOOL handled = YES;

    /* ── Navigation ── */
    if (flags == 0) {
        switch (ch) {
            case NSLeftArrowFunctionKey:
            case NSUpArrowFunctionKey:
                [NSApp sendAction:@selector(goToPreviousPage:) to:nil from:self];
                break;
            case NSRightArrowFunctionKey:
            case NSDownArrowFunctionKey:
                [NSApp sendAction:@selector(goToNextPage:) to:nil from:self];
                break;
            case NSPageUpFunctionKey:
                [NSApp sendAction:@selector(goToPreviousPage:) to:nil from:self];
                break;
            case NSPageDownFunctionKey:
                [NSApp sendAction:@selector(goToNextPage:) to:nil from:self];
                break;
            case NSHomeFunctionKey:
                [NSApp sendAction:@selector(goToFirstPage:) to:nil from:self];
                break;
            case NSEndFunctionKey:
                [NSApp sendAction:@selector(goToLastPage:) to:nil from:self];
                break;
            default:
                handled = NO;
                break;
        }
    }
    /* ── Zoom — Cmd + / Cmd - / Cmd 0 ── */
    else if (flags == NSCommandKeyMask) {
        /* Route through PDFViewerController which tracks the correct
         * WindowController instance — avoids GNUstep's duplicate
         * windowController bug where [[self window] windowController]
         * and _delegate may point to an empty instance. */
        id controller = [NSDocumentController sharedDocumentController];
        if (code == 24) {
            [controller zoomIn:self];
        } else if (code == 27) {
            [controller zoomOut:self];
        } else if (code == 29) {
            [controller zoomReset:self];
        } else {
            handled = NO;
        }
    } else {
        handled = NO;
    }

    if (!handled) {
        [super keyDown:event];
    }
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

            if (i == _activeHighlightIndex) {
                [ActiveHighlightColor() setFill];
            } else {
                [HighlightColor() setFill];
            }

            NSRectFillUsingOperation(r, NSCompositeSourceOver);
        }
    }

    /* 4. Text selection overlay */
    if (!NSIsEmptyRect(_selectionRect)) {
        [SelectionColor() setFill];
        NSRectFillUsingOperation(_selectionRect, NSCompositeSourceOver);

        /* Thin border around selection */
        [[NSColor colorWithDeviceRed:0.20 green:0.50 blue:1.0 alpha:0.70]
            setStroke];
        NSFrameRect(_selectionRect);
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

    /* Build a normalized rect from drag start to current position */
    CGFloat x = MIN(_dragStart.x, loc.x);
    CGFloat y = MIN(_dragStart.y, loc.y);
    CGFloat w = fabs(loc.x - _dragStart.x);
    CGFloat h = fabs(loc.y - _dragStart.y);

    _selectionRect = NSMakeRect(x, y, w, h);
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_isDragging) {
        return;
    }

    _isDragging = NO;

    /* Ignore tiny accidental drags (< 4 px in either dimension) */
    if (_selectionRect.size.width < 4.0 ||
        _selectionRect.size.height < 4.0) {
        _selectionRect = NSZeroRect;
        [self setNeedsDisplay:YES];
        return;
    }

    if (_delegate != nil &&
        [_delegate respondsToSelector:@selector(pageView:didSelectRect:)]) {
        [_delegate pageView:self didSelectRect:_selectionRect];
    }

    [self setNeedsDisplay:YES];
}

/* ── Copy via Edit menu ── */

- (IBAction)copy:(id)sender
{
    /*
     * The actual text extraction happens in WindowController, which
     * implements -copy: in the responder chain and has access to the
     * current PDFPage and zoom factor.
     * Forwarding up the chain is the correct pattern here.
     */
    [NSApp sendAction:@selector(copySelectedText:) to:nil from:self];
}

@end
