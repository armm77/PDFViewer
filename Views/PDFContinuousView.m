/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFContinuousView.h"
#import "DocumentScrollView.h"
#import "PDFViewerKeys.h"
#import "PDFViewerMarks.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"
#import "../PDF/PDFPageCache.h"

static const CGFloat kPageGap = 16.0;
static const CGFloat kSidePad = 32.0;   /* at each side of the pages */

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

    /* Place kept by -loadDocument:zoomFactor: */
    NSInteger    _keptPage;
    CGFloat      _keptFraction;    /* of the height of the page at the top */
    CGFloat      _keptOffset;      /* above that page, in the gap */
    CGFloat      _keptY;           /* where the view was left for it */
}
@end

@implementation PDFContinuousView

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        _searchIndex  = -1;
        _selectionPage = -1;
        _keptY         = -1.0;
    }
    return self;
}

+ (NSSize)pageMargins
{
    return NSMakeSize(kSidePad * 2.0, kPageGap * 2.0);
}

/** Search results come in points; the view draws at the current zoom. */
- (NSRect)_viewRectForMatch:(NSRect)rect inPage:(NSRect)pageFrame
{
    return NSMakeRect(pageFrame.origin.x + rect.origin.x * _zoomFactor,
                      pageFrame.origin.y + rect.origin.y * _zoomFactor,
                      rect.size.width  * _zoomFactor,
                      rect.size.height * _zoomFactor);
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque  { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }

/* ── Keyboard ── */

- (void)keyDown:(NSEvent *)event
{
    if (!PDFViewerHandleKey(event, self)) [super keyDown:event];
}

- (void)loadDocument:(PDFDocument *)document zoomFactor:(CGFloat)zoom
{
    /* What is at the top of the view must still be there afterwards. */
    NSRect    visible   = [self visibleRect];
    NSInteger page      = (document == _document)
                        ? [self _pageIndexAtHeight:NSMinY(visible)] : -1;
    CGFloat   middle    = 0.5;   /* of the width of the view */
    if (page >= 0) {
        /* If the user has not moved since the last time, the place is the one
         * known from then: working it out again from whole pixels would shift
         * the text little by little while the window is being resized. */
        if (NSMinY(visible) != _keptY) {
            NSRect  r    = [[_pageRects objectAtIndex:(NSUInteger)page] rectValue];
            CGFloat down = NSMinY(visible) - NSMinY(r);
            _keptPage     = page;
            _keptOffset   = MIN(down, 0.0);
            _keptFraction = MAX(down, 0.0) / NSHeight(r);
        }
        page = _keptPage;
        if ([self frame].size.width > 0.0) {
            middle = NSMidX(visible) / [self frame].size.width;
        }
    }

    /* The selection stays on the same words. */
    NSRect  selection = (document == _document) ? [self selectionRectInPageCoords]
                                                : NSZeroRect;
    CGFloat scale     = (_zoomFactor > 0.0) ? zoom / _zoomFactor : 1.0;

    _document   = document;
    _zoomFactor = zoom;
    [self _layoutPages];

    if (NSIsEmptyRect(selection)) {
        _selectionRect = NSZeroRect;
        _selectionPage = -1;
    } else {
        NSPoint corner = [[_pageRects objectAtIndex:(NSUInteger)_selectionPage]
                             rectValue].origin;
        _selectionRect = NSMakeRect(corner.x + NSMinX(selection) * scale,
                                    corner.y + NSMinY(selection) * scale,
                                    NSWidth(selection)  * scale,
                                    NSHeight(selection) * scale);
    }

    if (page >= 0) {
        NSRect r = [[_pageRects objectAtIndex:(NSUInteger)page] rectValue];
        CGFloat x = middle * [self frame].size.width
                  - [[self enclosingScrollView] contentSize].width / 2.0;
        [self _scrollToX:x y:NSMinY(r) + _keptFraction * NSHeight(r) + _keptOffset];
        _keptY = NSMinY([self visibleRect]);
    } else {
        _keptY = -1.0;   /* no place known */
    }
    [self setNeedsDisplay:YES];
}

/** The page at a height of the view, or the next one if it is in a gap;
 *  -1 when there is none. */
- (NSInteger)_pageIndexAtHeight:(CGFloat)y
{
    NSInteger count = (NSInteger)[_pageRects count];
    for (NSInteger i = 0; i < count; i++) {
        if (NSMaxY([[_pageRects objectAtIndex:(NSUInteger)i] rectValue]) > y) return i;
    }
    return count - 1;
}

/** Puts a point of the view at the top left of the visible area, as far as
 *  the document allows. */
- (void)_scrollToX:(CGFloat)x y:(CGFloat)y
{
    NSSize area = [[self enclosingScrollView] contentSize];
    NSSize size = [self frame].size;
    x = MAX(0.0, MIN(x, size.width  - area.width));
    y = MAX(0.0, MIN(y, size.height - area.height));
    [self scrollPoint:NSMakePoint(floor(x), floor(y))];
}

- (void)scrollToPageIndex:(NSInteger)index
{
    if (_pageRects == nil || index < 0 ||
        index >= (NSInteger)[_pageRects count]) return;

    NSRect r = [[_pageRects objectAtIndex:(NSUInteger)index] rectValue];
    r.origin.y    -= kPageGap / 2.0;
    r.size.height += kPageGap;

    if (r.size.height > [[self enclosingScrollView] contentSize].height) {
        /* It does not fit: show it from its beginning */
        [self _scrollToX:NSMinX([self visibleRect]) y:r.origin.y];
    } else {
        [self scrollRectToVisible:r];
    }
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

    NSRect viewRect = [self _viewRectForMatch:rect inPage:pageFrame];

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

    _selectionRect = PDFViewerRectBetween(_dragStart, loc);
    [self setNeedsDisplay:YES];
    [self autoscroll:event];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!_isDragging) return;
    _isDragging = NO;

    if (PDFViewerIsClick(_selectionRect)) {
        _selectionRect = NSZeroRect;
        _selectionPage = -1;
    }
    [self setNeedsDisplay:YES];
}

- (void)scrollSelectionToVisible
{
    [self scrollRectToVisible:NSInsetRect(_selectionRect, -20.0, -20.0)];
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

        NSImage *image = [[PDFPageCache sharedCache]
                             imageForPage:page width:pageFrame.size.width];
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
                NSRect viewRect  = [self _viewRectForMatch:matchRect inPage:pageFrame];

                if (!NSIntersectsRect(viewRect, dirtyRect)) continue;

                PDFViewerMarkMatch(viewRect, r == _searchIndex);
            }
        }

        /* ── Text selection overlay (only on the selected page) ── */
        if (_selectionPage == i && !NSIsEmptyRect(_selectionRect)) {
            NSRect clipped = NSIntersectionRect(_selectionRect, pageFrame);
            if (!NSIsEmptyRect(clipped)) PDFViewerMarkSelection(clipped);
        }

        /* Page border */
        [[NSColor colorWithDeviceWhite:0.3 alpha:0.4] setStroke];
        [NSBezierPath strokeRect:NSInsetRect(pageFrame, -0.5, -0.5)];
    }
}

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
    CGFloat   fullHeight  = kPageGap;

    for (NSInteger i = 0; i < count; i++) {
        NSSize ps = [_document pageSizeAtIndex:i];
        CGFloat w = ceil(ps.width * _zoomFactor);
        if (w > maxWidth) maxWidth = w;
        fullHeight += ceil(ps.height * _zoomFactor) + kPageGap;
    }

    CGFloat viewWidth = maxWidth + kSidePad * 2.0;

    NSScrollView *sv = [self enclosingScrollView];
    if (sv != nil) {
        if ([sv isKindOfClass:[DocumentScrollView class]]) {
            [(DocumentScrollView *)sv
                showScrollersForDocumentSize:NSMakeSize(viewWidth, fullHeight)];
        }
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
