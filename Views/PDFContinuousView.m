/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFContinuousView.h"
#import "../Application/PDFViewerController.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"
#import "../PDF/PDFPageCache.h"

static const CGFloat kPageGap = 16.0;

/* ── Highlight colors (same as PDFPageView) ── */

static NSColor *HighlightColor(void)
{
    return [NSColor colorWithDeviceRed:1.0 green:0.9 blue:0.0 alpha:0.40];
}
static NSColor *ActiveHighlightColor(void)
{
    return [NSColor colorWithDeviceRed:1.0 green:0.55 blue:0.0 alpha:0.55];
}
static NSColor *SelectionColor(void)
{
    return [NSColor colorWithDeviceRed:0.20 green:0.50 blue:1.0 alpha:0.30];
}

@interface PDFContinuousView ()
{
    PDFDocument *_document;
    CGFloat      _zoomFactor;
    NSArray     *_pageRects;    /* NSValue(NSRect) — frame of each page in view coords */

    /* Search state */
    NSArray     *_searchResults;   /* [{page, rect}] */
    NSInteger    _searchIndex;     /* active match index, -1 = none */

    /* Text selection drag state */
    NSInteger    _selectionPage;   /* page being selected, -1 = none */
    NSRect       _selectionRect;   /* rect in view coords */
    BOOL         _isDragging;
    NSPoint      _dragStart;
}
@end

@implementation PDFContinuousView

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        _searchIndex  = -1;
        _selectionPage = -1;
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque  { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

/* ── Keyboard ── */

- (void)keyDown:(NSEvent *)event
{
    NSUInteger flags = [event modifierFlags] &
                       (NSCommandKeyMask | NSShiftKeyMask |
                        NSControlKeyMask | NSAlternateKeyMask);
    NSString  *chars = [event charactersIgnoringModifiers];
    unichar    ch    = ([chars length] > 0) ? [chars characterAtIndex:0] : 0;
    unsigned short code = [event keyCode];

    BOOL handled = YES;

    if (flags == 0) {
        switch (ch) {
            case NSLeftArrowFunctionKey:
            case NSUpArrowFunctionKey:
            case NSPageUpFunctionKey:
                [NSApp sendAction:@selector(goToPreviousPage:) to:nil from:self];
                break;
            case NSRightArrowFunctionKey:
            case NSDownArrowFunctionKey:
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
    } else if (flags == NSCommandKeyMask) {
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

    if (!handled) [super keyDown:event];
}

/* ── Public — document ── */

- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom
{
    _document   = document;
    _zoomFactor = zoom;
    [self _layoutPages];
    [self setNeedsDisplay:YES];
}

- (void)scrollToPageIndex:(NSInteger)index
{
    if (_pageRects == nil || index < 0 ||
        index >= (NSInteger)[_pageRects count]) return;

    NSRect r = [[_pageRects objectAtIndex:(NSUInteger)index] rectValue];
    r.origin.y    -= kPageGap / 2.0;
    r.size.height += kPageGap;
    [self scrollRectToVisible:r];
}

- (NSInteger)currentPageIndex
{
    if (_pageRects == nil) return 0;

    NSScrollView *sv = [self enclosingScrollView];
    if (sv == nil) return 0;

    CGFloat midY    = NSMidY([[sv contentView] documentVisibleRect]);
    NSInteger best  = 0;
    CGFloat bestDist = CGFLOAT_MAX;

    for (NSInteger i = 0; i < (NSInteger)[_pageRects count]; i++) {
        NSRect r    = [[_pageRects objectAtIndex:(NSUInteger)i] rectValue];
        CGFloat mid = NSMidY(r);
        CGFloat dist = fabs(mid - midY);
        if (dist < bestDist) { bestDist = dist; best = i; }
    }
    return best;
}

/* ── Public — search highlights ── */

- (void)setSearchResults:(NSArray *)results activeIndex:(NSInteger)index
{
    _searchResults = results;
    _searchIndex   = index;
    /* Clear any text selection when search results arrive */
    _selectionPage = -1;
    _selectionRect = NSZeroRect;
    _isDragging    = NO;
    [self setNeedsDisplay:YES];
}

- (void)scrollActiveSearchResultToVisible
{
    if (_searchResults == nil || _searchIndex < 0 ||
        _searchIndex >= (NSInteger)[_searchResults count]) return;

    NSDictionary *result = _searchResults[(NSUInteger)_searchIndex];
    NSInteger     page   = [result[@"page"] integerValue];
    NSRect        rect   = [result[@"rect"] rectValue];

    if (_pageRects == nil || page >= (NSInteger)[_pageRects count]) return;

    NSRect pageFrame = [[_pageRects objectAtIndex:(NSUInteger)page] rectValue];

    /* Convert match rect (in page-local coords) to view coords */
    NSRect viewRect = NSMakeRect(
        pageFrame.origin.x + rect.origin.x,
        pageFrame.origin.y + rect.origin.y,
        rect.size.width,
        rect.size.height);

    [self scrollRectToVisible:NSInsetRect(viewRect, -20.0, -20.0)];
}

- (void)clearHighlightsAndSelection
{
    _searchResults = nil;
    _searchIndex   = -1;
    _selectionPage = -1;
    _selectionRect = NSZeroRect;
    _isDragging    = NO;
    [self setNeedsDisplay:YES];
}

/* ── Public — hit test ── */

- (NSInteger)pageIndexForPoint:(NSPoint)point pageRect:(NSRect *)outPageRect
{
    if (_pageRects == nil) return NSNotFound;

    for (NSInteger i = 0; i < (NSInteger)[_pageRects count]; i++) {
        NSRect r = [[_pageRects objectAtIndex:(NSUInteger)i] rectValue];
        if (NSPointInRect(point, r)) {
            if (outPageRect) *outPageRect = r;
            return i;
        }
    }
    return NSNotFound;
}

/* ── Mouse — text selection ── */

- (void)mouseDown:(NSEvent *)event
{
    NSPoint loc = [self convertPoint:[event locationInWindow] fromView:nil];

    NSRect pageFrame;
    NSInteger page = [self pageIndexForPoint:loc pageRect:&pageFrame];

    if (page == NSNotFound) {
        _isDragging    = NO;
        _selectionPage = -1;
        _selectionRect = NSZeroRect;
        [self setNeedsDisplay:YES];
        return;
    }

    /* Clear search highlights when starting a new selection */
    _searchResults = nil;
    _searchIndex   = -1;

    _selectionPage  = page;
    _dragStart      = loc;
    _selectionRect  = NSZeroRect;
    _isDragging     = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event
{
    if (!_isDragging) return;

    NSPoint loc = [self convertPoint:[event locationInWindow] fromView:nil];

    CGFloat x = MIN(_dragStart.x, loc.x);
    CGFloat y = MIN(_dragStart.y, loc.y);
    CGFloat w = fabs(loc.x - _dragStart.x);
    CGFloat h = fabs(loc.y - _dragStart.y);

    _selectionRect = NSMakeRect(x, y, w, h);
    [self setNeedsDisplay:YES];
    [self autoscroll:event];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_isDragging) return;
    _isDragging = NO;

    if (_selectionRect.size.width < 4.0 || _selectionRect.size.height < 4.0) {
        _selectionRect = NSZeroRect;
        _selectionPage = -1;
        [self setNeedsDisplay:YES];
        return;
    }

    /* Notify WindowController so it can extract text and copy to pasteboard */
    [NSApp sendAction:@selector(copySelectedText:) to:nil from:self];
    [self setNeedsDisplay:YES];
}

- (IBAction)copy:(id)sender
{
    [NSApp sendAction:@selector(copySelectedText:) to:nil from:self];
}

/**
 * Returns the selection rect intersected with the selected page's frame,
 * expressed in page-local coordinates (origin at page top-left).
 * Returns NSZeroRect if no selection is active.
 */
- (NSRect)selectionRectInPageCoords
{
    if (_selectionPage < 0 || NSIsEmptyRect(_selectionRect)) return NSZeroRect;
    if (_pageRects == nil ||
        _selectionPage >= (NSInteger)[_pageRects count]) return NSZeroRect;

    NSRect pageFrame = [[_pageRects objectAtIndex:(NSUInteger)_selectionPage] rectValue];
    NSRect clipped   = NSIntersectionRect(_selectionRect, pageFrame);
    if (NSIsEmptyRect(clipped)) return NSZeroRect;

    /* Convert to page-local coords */
    return NSMakeRect(
        clipped.origin.x - pageFrame.origin.x,
        clipped.origin.y - pageFrame.origin.y,
        clipped.size.width,
        clipped.size.height);
}

- (NSInteger)selectionPageIndex
{
    return _selectionPage;
}

/* ── Drawing ── */

- (void)drawRect:(NSRect)dirtyRect
{
    [[NSColor colorWithDeviceWhite:0.55 alpha:1.0] setFill];
    NSRectFill(dirtyRect);

    if (_document == nil || _pageRects == nil) return;

    NSInteger count = [_document pageCount];

    for (NSInteger i = 0; i < count; i++) {
        NSRect pageFrame = [[_pageRects objectAtIndex:(NSUInteger)i] rectValue];
        if (!NSIntersectsRect(pageFrame, dirtyRect)) continue;

        /* White page background */
        [[NSColor whiteColor] setFill];
        NSRectFill(pageFrame);

        /* Render via cache */
        PDFPage *page = [_document pageAtIndex:i];
        if (page == nil) continue;

        CGFloat  tw    = pageFrame.size.width;
        NSImage *image = [[PDFPageCache sharedCache] cachedImageForPage:page
                                                                   width:tw];
        if (image == nil) {
            image = [page renderAtWidth:tw];
            if (image != nil) {
                [[PDFPageCache sharedCache] cacheImage:image forPage:page width:tw];
            }
        }
        if (image != nil) {
            [image drawInRect:pageFrame
                     fromRect:NSZeroRect
                    operation:NSCompositeSourceOver
                     fraction:1.0];
        }

        /* ── Search highlight overlays ── */
        if (_searchResults != nil) {
            for (NSInteger r = 0; r < (NSInteger)[_searchResults count]; r++) {
                NSDictionary *result = _searchResults[(NSUInteger)r];
                if ([result[@"page"] integerValue] != i) continue;

                NSRect matchRect = [result[@"rect"] rectValue];
                NSRect viewRect  = NSMakeRect(
                    pageFrame.origin.x + matchRect.origin.x,
                    pageFrame.origin.y + matchRect.origin.y,
                    matchRect.size.width,
                    matchRect.size.height);

                if (!NSIntersectsRect(viewRect, dirtyRect)) continue;

                if (r == _searchIndex) {
                    [ActiveHighlightColor() setFill];
                } else {
                    [HighlightColor() setFill];
                }
                NSRectFillUsingOperation(viewRect, NSCompositeSourceOver);
            }
        }

        /* ── Text selection overlay (only on the selected page) ── */
        if (_selectionPage == i && !NSIsEmptyRect(_selectionRect)) {
            NSRect clipped = NSIntersectionRect(_selectionRect, pageFrame);
            if (!NSIsEmptyRect(clipped)) {
                [SelectionColor() setFill];
                NSRectFillUsingOperation(clipped, NSCompositeSourceOver);
                [[NSColor colorWithDeviceRed:0.20 green:0.50 blue:1.0 alpha:0.70] setStroke];
                NSFrameRect(clipped);
            }
        }

        /* Page border */
        [[NSColor colorWithDeviceWhite:0.3 alpha:0.4] setStroke];
        [NSBezierPath strokeRect:NSInsetRect(pageFrame, -0.5, -0.5)];
    }
}

/* ── Private ── */

- (void)_layoutPages
{
    if (_document == nil) {
        _pageRects = nil;
        [self setFrameSize:NSMakeSize(0, 0)];
        return;
    }

    NSInteger count       = [_document pageCount];
    CGFloat   maxWidth    = 0.0;
    CGFloat   totalHeight = kPageGap;

    for (NSInteger i = 0; i < count; i++) {
        NSSize ps = [_document pageSizeAtIndex:i];
        CGFloat w = ceil(ps.width * _zoomFactor);
        if (w > maxWidth) maxWidth = w;
    }

    CGFloat sidePad   = kPageGap * 2.0;
    CGFloat viewWidth = maxWidth + sidePad * 2.0;

    NSScrollView *sv = [self enclosingScrollView];
    if (sv != nil) {
        CGFloat clipWidth = [[sv contentView] bounds].size.width;
        if (clipWidth > viewWidth) viewWidth = clipWidth;
    }

    NSMutableArray *rects = [NSMutableArray arrayWithCapacity:(NSUInteger)count];
    for (NSInteger i = 0; i < count; i++) {
        NSSize  ps = [_document pageSizeAtIndex:i];
        CGFloat pw = ceil(ps.width  * _zoomFactor);
        CGFloat ph = ceil(ps.height * _zoomFactor);
        CGFloat x  = floor((viewWidth - pw) / 2.0);
        NSRect  r  = NSMakeRect(x, totalHeight, pw, ph);
        [rects addObject:[NSValue valueWithRect:r]];
        totalHeight += ph + kPageGap;
    }

    _pageRects = [rects copy];
    [self setFrameSize:NSMakeSize(viewWidth, totalHeight)];
}

@end
