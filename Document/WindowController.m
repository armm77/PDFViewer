/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "WindowController.h"
#import "PDFViewerDocument.h"
#import "../Application/PDFViewerController.h"
#import "../Views/DocumentScrollView.h"
#import "../Views/PDFPageView.h"
#import "../Views/PDFContinuousView.h"
#import "../Views/ThumbnailView.h"
#import "../PDF/PDFDocument.h"
#import "../PDF/PDFPage.h"
#import "../PDF/PDFPageCache.h"
#import "../Panels/FindPanel.h"
#import "../Views/PDFViewerZoom.h"

/**
 * GrayContainerView — opaque NSView that paints the same gray as the
 * scroll view background. Used as the _pageContainer for PDFPageView
 * in Single Page mode so that when the page shrinks (zoom out), the
 * surrounding area repaints correctly and leaves no ghost trails.
 */
@interface GrayContainerView : NSView
@end

@implementation GrayContainerView
- (BOOL)isOpaque { return YES; }
/* As the clip view and the page: GNUstep scrolls to the wrong place otherwise. */
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)rect
{
    [[NSColor colorWithDeviceWhite:0.55 alpha:1.0] setFill];
    NSRectFill(rect);
}
@end

/* ── Constants ─────────────────────────────────────────────────── */

static const CGFloat kSidebarWidth = 120.0;

/** Fraction of the screen's available height used when auto-sizing a
 *  document window on open, leaving room at the bottom (e.g. for minimised
 *  application icons). */
static const CGFloat kWindowHeightFraction = 0.93;

/** Toolbar height used ONLY as a fallback before the nib's navbar is
 *  available; the real height is read from the navbar at runtime. */
static const CGFloat kDefaultNavbarHeight = 38.0;

/** Minimum usable page area below the toolbar; the window's minimum size is
 *  derived from this plus the actual toolbar dimensions (no fixed window size). */
static const CGFloat kMinPageAreaHeight = 200.0;

/** Thumbnail sidebar slide animation timing. */
static const NSTimeInterval kThumbAnimDuration = 0.18;
static const NSTimeInterval kThumbAnimInterval = 1.0 / 60.0;

/** NSUserDefaults key: maps a PDF file path → @{ @"page": n, @"closed": time } so
 *  "Start on the last viewed page" can restore the last position. */
static NSString *const kDocumentStateKey = @"PDFViewerDocumentState";

/** Documents whose last page is remembered: the ones closed most recently. */
static const NSUInteger kMaxDocumentStates = 200;

/** NSUserDefaults key: last window position (NSStringFromPoint), restored
 *  when a document opens. */
static NSString *const kWindowOriginKey = @"PDFViewerWindowOrigin";

/** NSUserDefaults keys for global UI state that persists across launches:
 *  the thumbnail sidebar visibility and the zoom (mode + fixed level). The
 *  view mode is intentionally NOT persisted — it is governed by the
 *  "first-time view mode" preference. */
static NSString *const kThumbnailsVisibleKey = @"PDFViewerThumbnailsVisible";
static NSString *const kZoomModeKey          = @"PDFViewerSavedZoomMode";
static NSString *const kZoomLevelIndexKey    = @"PDFViewerSavedZoomLevelIndex";

/* ── Private method declarations ─────────────────────────────────── */

@interface WindowController ()
- (void)_configureGORMOutlets;
- (void)_layoutSubviews;
- (void)awakeFromNib;
- (void)_goToPage:(NSInteger)index;
- (void)_goToPagePushingHistory:(NSInteger)index;
- (void)_recordJumpToPage:(NSInteger)index;
- (void)_renderCurrentPage;
- (void)_updatePageLabel;
- (void)_selectZoomPopupForMode:(PDFZoomMode)mode;
- (void)_sizeWindowToPage;
- (CGFloat)_navbarHeight;
- (NSRect)_thumbnailTargetFrame:(BOOL)showing;
- (void)_thumbnailAnimationTick:(NSTimer *)timer;
- (void)_runSearchForQuery:(NSString *)query;
- (void)_applySearchResults;
- (void)_showHighlights;
- (void)_forgetSearch;
- (void)_scrollViewDidScroll:(NSNotification *)note;
- (void)windowDidResize:(NSNotification *)notification;
- (void)windowDidMove:(NSNotification *)notification;
- (void)_saveWindowOrigin;
- (void)_saveUIState;
- (void)_centerPageView;
- (void)showInfoPanel:(id)sender;
- (void)_applyZoomIndex:(NSInteger)idx;
- (CGFloat)_fitWidthZoomFactor;
- (CGFloat)_fitPageZoomFactor;
- (void)_updateZoomFactor;
- (void)_applyZoomMode:(PDFZoomMode)mode;
- (NSView *)_documentView;
- (NSString *)_selectedText;
- (BOOL)_hasSelection;
- (NSSize)_pageSizeToFit;
- (void)_redrawDocument;
- (void)_layoutContinuousView;
- (void)_scrollContinuousViewToPage:(NSInteger)index;
- (void)_scrollToTopOfPage;
- (void)_installClipView;
- (NSPoint)_freeOriginForFrame:(NSRect)frame visibleArea:(NSRect)visible;
- (NSSize)_documentAreaWithVerticalScroller:(BOOL)scroller;
- (void)_syncZoomPopup;
- (void)_applyFitZoom;
- (CGFloat)_zoomFactorForLevelIndex:(NSInteger)idx;
- (void)_determineInitialStateForDocument:(id)document;
- (NSDictionary *)_savedStateForPath:(NSString *)path;
- (void)_saveDocumentState;
- (void)_preferencesDidChange:(NSNotification *)note;
@end

@implementation WindowController

- (instancetype)init
{
    /* Prevent GNUstep from creating an empty WindowController instance
     * during NSApplicationMain session restoration. Only initForDocument:
     * is a valid entry point. */
    return nil;
}

- (instancetype)initForDocument:(PDFViewerDocument *)document
{
    NSParameterAssert(document != nil);

    /* The window is made here and -awakeFromNib puts in it what Document.gorm has.
     * The one of Document.gorm is not used because it is a panel, which cannot be
     * the main window: with the Find or the Info panel active, the application
     * would not know which document is in use. */
    NSRect   frame = NSMakeRect(0, 0, 600, 600);
    NSWindow *win  = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSTitledWindowMask
                           | NSClosableWindowMask
                           | NSMiniaturizableWindowMask
                           | NSResizableWindowMask
                  backing:NSBackingStoreBuffered
                    defer:YES];

    self = [super initWithWindow:win];
    if (self == nil) {
        return nil;
    }

    _currentPage        = 0;
    _zoomLevelIndex     = kDefaultZoomIndex;
    _zoomFactor         = [self _zoomFactorForLevelIndex:kDefaultZoomIndex];
    _thumbnailsVisible  = NO;
    _searchResults      = nil;
    _searchIndex        = -1;
    _navHistory         = [NSMutableArray array];
    _navHistoryIndex    = -1;
    _zoomMode           = PDFZoomModeFixed;
    _pendingInitialPage = 0;
    _didInitialLoad     = NO;

    [self setDocument:document];
    [self _determineInitialStateForDocument:document];

    /* Re-render this window when the 100% calibration changes in Preferences. */
    [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(_preferencesDidChange:)
                   name:PDFViewerPreferencesDidChangeNotification
                 object:nil];

    /* Load Document.gorm — awakeFromNib fires after outlets are connected. */
    NSArray *objects = nil;
    if (![[NSBundle mainBundle] loadNibNamed:@"Document"
                                       owner:self
                             topLevelObjects:&objects]) {
        NSLog(@"[WindowController] ERROR: Could not load Document.gorm");
    }

    _nibObjects = objects;   /* released with this controller */

    /* It may be marked "Visible At Launch" in GORM, and it is empty now. */
    for (id object in _nibObjects) {
        if ([object isKindOfClass:[NSWindow class]]) [object orderOut:nil];
    }

    return self;
}

- (void)awakeFromNib
{
    /* awakeFromNib can be called more than once if the nib is loaded
     * multiple times (one per document). Guard against double-init. */
    if (_scrollView != nil) return;

    /* Take the contents of the window of the nib. */
    NSWindow *window    = [self window];
    NSWindow *nibWindow = [_navbar window];
    if (nibWindow != nil && nibWindow != window) {
        NSView *content = [nibWindow contentView];
        [window setContentSize:[content frame].size];
        [nibWindow setContentView:[[NSView alloc] initWithFrame:[content frame]]];
        [window setContentView:content];
    }
    [window setDelegate:(id)self];

    /* Minimum size derived from the toolbar (so it never clips) plus a
     * minimum visible page area — no arbitrary fixed window size. The
     * open size itself comes from -_sizeWindowToPage (% height,
     * proportional width). */
    [window setMinSize:NSMakeSize([_navbar frame].size.width,
                                  [self _navbarHeight] + kMinPageAreaHeight)];

    [self _configureGORMOutlets];
}

/** Called from awakeFromNib — all GORM outlets are connected at this point. */
- (void)_configureGORMOutlets
{
    NSView *content = [[self window] contentView];

    /* ── Zoom popup ── */
    [_zoomPopup removeAllItems];
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        [_zoomPopup addItemWithTitle:
            [NSString stringWithFormat:@"%.0f %%", kZoomLevels[i] * 100.0]];
    }
    [[_zoomPopup menu] addItem:[NSMenuItem separatorItem]];
    [_zoomPopup addItemWithTitle:@"Fit Width"];
    [[_zoomPopup lastItem] setTag:PDFZoomModeFitWidth];
    [_zoomPopup addItemWithTitle:@"Fit Page"];
    [[_zoomPopup lastItem] setTag:PDFZoomModeFitPage];
    [self _syncZoomPopup];

    /* ── Total-pages label: left-align so "of N" isn't clipped ── */
    /* Return in the field goes to that page; leaving the field does not. */
    [_pageField setTarget:self];
    [_pageField setAction:@selector(goToPageFromField:)];
    [[_pageField cell] setSendsActionOnEndEditing:NO];

    if (_totalLabel != nil) {
        [_totalLabel setAlignment:NSLeftTextAlignment];
        [[_totalLabel cell] setAlignment:NSLeftTextAlignment];
        NSRect tf = [_totalLabel frame];
        if (tf.size.width < 60.0) {
            tf.size.width = 60.0;
            [_totalLabel setFrame:tf];
        }
    }

    /* ── Document scroll view ──
     * Replace _documentContainer NSBox with a real NSScrollView at the same frame. */
    NSRect docFrame = (_documentContainer != nil)
        ? [_documentContainer frame]
        : NSMakeRect(0, 0, [content bounds].size.width,
                           [content bounds].size.height - [self _navbarHeight]);

    if (_documentContainer != nil) {
        [_documentContainer removeFromSuperview];
    }

    _scrollView = [[DocumentScrollView alloc] initWithFrame:docFrame];
    [self _installClipView];
    [_scrollView setDrawsBackground:YES];
    [_scrollView setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];
    [_scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    /* Add below navbar in Z-order */
    [content addSubview:_scrollView positioned:NSWindowBelow relativeTo:_navbar];

    _pageContainer = [[GrayContainerView alloc]
                        initWithFrame:[[_scrollView contentView] bounds]];
    [_pageContainer setAutoresizingMask:NSViewNotSizable];

    _pageView = [[PDFPageView alloc] initWithFrame:[_pageContainer bounds]];
    [_pageContainer addSubview:_pageView];

    _continuousView = [[PDFContinuousView alloc]
                        initWithFrame:[[_scrollView contentView] bounds]];

    if (_viewMode == PDFViewModeContinuous) {
        [_scrollView setDocumentView:_continuousView];
    } else {
        [_scrollView setDocumentView:_pageContainer];
    }

    /* ── Thumbnail view ──
     * ThumbnailView already contains its own internal NSScrollView+NSTableView,
     * so we add it directly to the content view (NOT wrapped in another
     * scroll view, which would create a double scroll bar). */
    NSRect thumbFrame = (_thumbnailContainer != nil)
        ? [_thumbnailContainer frame]
        : NSMakeRect(0, 0, kSidebarWidth, docFrame.size.height);

    if (_thumbnailContainer != nil) {
        [_thumbnailContainer removeFromSuperview];
    }

    _thumbnailView = [[ThumbnailView alloc] initWithFrame:thumbFrame];
    [_thumbnailView setDelegate:(id)self];
    [content addSubview:_thumbnailView positioned:NSWindowBelow relativeTo:_navbar];
    [_thumbnailView setHidden:YES];

    /* ── Separator line: a 1px groove box drawn just below the navbar to
     * divide the controls area from the document/thumbnail area. ── */
    _separatorLine = [[NSBox alloc] initWithFrame:NSMakeRect(0, 0, 10, 2)];
    [_separatorLine setBoxType:NSBoxSeparator];
    [_separatorLine setBorderType:NSGrooveBorder];
    [_separatorLine setTitlePosition:NSNoTitle];
    [content addSubview:_separatorLine positioned:NSWindowBelow relativeTo:_navbar];

    /* ── Initial layout ── */
    [self _layoutSubviews];
}


/** Gives the scroll view a new clip view, and follows its scrolling. */
- (void)_installClipView
{
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    CenteredClipView     *clip   = [[CenteredClipView alloc]
        initWithFrame:[[_scrollView contentView] frame]];

    [center removeObserver:self
                      name:NSViewBoundsDidChangeNotification
                    object:nil];
    [_scrollView setContentView:clip];
    [clip setPostsBoundsChangedNotifications:YES];
    [center addObserver:self
               selector:@selector(_scrollViewDidScroll:)
                   name:NSViewBoundsDidChangeNotification
                 object:clip];
}

/* ── Public ── */

- (NSInteger)currentPageIndex
{
    return _currentPage;
}

- (void)showInfoPanel:(id)sender
{
    /* Call PDFViewerController directly — using sendAction:to:nil causes
     * infinite recursion because WindowController is found first in the
     * responder chain and calls itself. */
    PDFViewerController *controller =
        (PDFViewerController *)[NSDocumentController sharedDocumentController];
    [controller showInfoPanel:sender];
}

- (void)reloadDocument
{
    _pdfDocument = [(PDFViewerDocument *)[self document] pdfDocument];

    NSInteger pageCount = [_pdfDocument pageCount];
    if (!_didInitialLoad) {
        /* First load: restore the page chosen in _determineInitialState. */
        _currentPage    = MAX(0, MIN(_pendingInitialPage, pageCount - 1));
        _didInitialLoad = YES;

        /* Size the window to the page's aspect ratio at kWindowHeightFraction
         * of the screen height (it adds the sidebar width when the thumbnails
         * are shown). Runs while the window is still hidden; the navbar chrome
         * metrics come from the loaded nib, so they are valid before showing. */
        [self _sizeWindowToPage];

        /* Apply the restored zoom (mode + level) against the final document
         * area, and reflect it in the popup. */
        [self _updateZoomFactor];
        [self _syncZoomPopup];
    } else {
        /* Revert: keep the current position and zoom, clamped. */
        _currentPage = MAX(0, MIN(_currentPage, pageCount - 1));
    }

    /* The file may have changed since its pages were drawn. */
    [[PDFPageCache sharedCache]
        invalidateEntriesForDocumentPath:[_pdfDocument filePath]];
    [self _forgetSearch];   /* the matches were those of the previous contents */
    [self synchronizeWindowTitleWithDocumentName];

    [_thumbnailView reloadWithDocument:_pdfDocument];
    [_thumbnailView selectPageAtIndex:_currentPage];

    if (_viewMode == PDFViewModeContinuous) {
        [self _layoutContinuousView];
        [self _scrollContinuousViewToPage:_currentPage];
    } else {
        [self _renderCurrentPage];
    }

    [self _updatePageLabel];

    /* Give keyboard focus to the document view immediately after loading
     * so navigation keys work without requiring a click first. */
    [[self window] makeFirstResponder:[self _documentView]];
}

/* ── Actions ── */

- (IBAction)goToFirstPage:(id)sender    { [self _goToPagePushingHistory:0]; }
- (IBAction)goToPreviousPage:(id)sender { [self _goToPagePushingHistory:_currentPage - 1]; }
- (IBAction)goToNextPage:(id)sender     { [self _goToPagePushingHistory:_currentPage + 1]; }
- (IBAction)goToLastPage:(id)sender
{
    [self _goToPagePushingHistory:[_pdfDocument pageCount] - 1];
}

- (IBAction)goToPageFromField:(id)sender
{
    NSInteger  page    = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[_pageField stringValue]];
    if ([scanner scanInteger:&page] && [scanner isAtEnd]) {
        [self _goToPagePushingHistory:page - 1];   /* the nearest that exists */
    } else {
        NSBeep();
    }
    [self _updatePageLabel];   /* the field shows the page there is, not the text */
}

/* ── Navigation history ── */

- (IBAction)goBack:(id)sender
{
    if (_navHistoryIndex <= 0) return;
    _navHistoryIndex--;
    NSInteger page = [_navHistory[_navHistoryIndex] integerValue];
    [self _goToPage:page];
}

- (IBAction)goForward:(id)sender
{
    if (_navHistoryIndex >= (NSInteger)[_navHistory count] - 1) return;
    _navHistoryIndex++;
    NSInteger page = [_navHistory[_navHistoryIndex] integerValue];
    [self _goToPage:page];
}

/** Goes to a page, or to the nearest that exists, so that Back returns here. */
- (void)_goToPagePushingHistory:(NSInteger)index
{
    PDFDocument *doc = _pdfDocument;
    if (doc == nil) return;

    NSInteger clamped = MAX(0, MIN(index, [doc pageCount] - 1));
    if (clamped == _currentPage) return;

    [self _recordJumpToPage:clamped];
    [self _goToPage:clamped];
}

/** Adds to the history the step from the present page to another one. */
- (void)_recordJumpToPage:(NSInteger)index
{
    /* Truncate forward history */
    if (_navHistoryIndex < (NSInteger)[_navHistory count] - 1) {
        [_navHistory removeObjectsInRange:
            NSMakeRange((NSUInteger)(_navHistoryIndex + 1),
                        [_navHistory count] - (NSUInteger)(_navHistoryIndex + 1))];
    }

    /* Push current page before leaving */
    if (_navHistory.count == 0 ||
        [_navHistory.lastObject integerValue] != _currentPage) {
        [_navHistory addObject:@(_currentPage)];
    }

    [_navHistory addObject:@(index)];
    _navHistoryIndex = (NSInteger)[_navHistory count] - 1;

    /* Cap history at 100 entries */
    while ([_navHistory count] > 100) {
        [_navHistory removeObjectAtIndex:0];
        _navHistoryIndex--;
    }
}

- (IBAction)zoomChanged:(id)sender
{
    NSMenuItem *item = (NSMenuItem *)[_zoomPopup selectedItem];
    NSInteger   tag  = [item tag];

    if (tag == PDFZoomModeFitWidth) {
        [self zoomFitWidth:sender];
        return;
    }
    if (tag == PDFZoomModeFitPage) {
        [self zoomFitPage:sender];
        return;
    }

    NSInteger idx = [_zoomPopup indexOfSelectedItem];
    if (idx >= 0 && idx < kZoomLevelCount) {
        [self _applyZoomIndex:idx];
    } else {
        /* The separator line: it is not a zoom, so show the current one. */
        [self _syncZoomPopup];
    }
}

- (IBAction)zoomFitWidth:(id)sender
{
    [self _applyZoomMode:PDFZoomModeFitWidth];
}

- (IBAction)zoomFitPage:(id)sender
{
    [self _applyZoomMode:PDFZoomModeFitPage];
    if (_viewMode == PDFViewModeContinuous) {
        [self _scrollContinuousViewToPage:_currentPage];   /* the whole of it */
    }
}

/** Room for the document, with or without the vertical scroller. It comes from
 *  the size of the scroll view and not from what is visible now, for that
 *  depends on the scrollers that the previous zoom needed. */
- (NSSize)_documentAreaWithVerticalScroller:(BOOL)scroller
{
    NSSize area = [_scrollView areaWithVerticalScroller:scroller
                                     horizontalScroller:NO];
    if (_viewMode == PDFViewModeContinuous) {
        NSSize margins = [PDFContinuousView pageMargins];
        area.width  -= margins.width;
        area.height -= margins.height;
    }
    /* The images are rounded up to whole pixels: keep them from taking one more. */
    area.width  = floor(area.width)  - 0.01;
    area.height = floor(area.height) - 0.01;
    return area;
}

- (CGFloat)_fitWidthZoomFactor
{
    if (_pdfDocument == nil) return 1.0;
    NSSize pageSize = [self _pageSizeToFit];
    if (pageSize.width <= 0.0) return 1.0;

    /* Without the vertical scroller, if the whole document fits that way. */
    NSSize  area   = [self _documentAreaWithVerticalScroller:NO];
    CGFloat factor = area.width / pageSize.width;
    BOOL    single = (_viewMode == PDFViewModeSinglePage ||
                      [_pdfDocument pageCount] == 1);
    if (!single || pageSize.height * factor > area.height) {
        area   = [self _documentAreaWithVerticalScroller:YES];
        factor = area.width / pageSize.width;
    }
    return (factor > 0.0) ? factor : 1.0;
}

- (CGFloat)_fitPageZoomFactor
{
    if (_pdfDocument == nil) return 1.0;
    NSSize pageSize = [self _pageSizeToFit];
    if (pageSize.width <= 0.0 || pageSize.height <= 0.0) return 1.0;

    BOOL    scroller = (_viewMode == PDFViewModeContinuous &&
                        [_pdfDocument pageCount] > 1);
    NSSize  area     = [self _documentAreaWithVerticalScroller:scroller];
    CGFloat factor   = MIN(area.width  / pageSize.width,
                           area.height / pageSize.height);
    return (factor > 0.0) ? factor : 1.0;
}

- (void)_applyFitZoom
{
    if (_zoomMode == PDFZoomModeFixed) return;

    CGFloat before = _zoomFactor;
    [self _updateZoomFactor];
    if (fabs(before - _zoomFactor) < 0.001) {
        _zoomFactor = before;
        return;
    }
    [self _redrawDocument];
}

/** Works out the factor again, from the mode in use and, in the fit modes, from
 *  the window and the page there are now. */
- (void)_updateZoomFactor
{
    switch (_zoomMode) {
        case PDFZoomModeFitWidth: _zoomFactor = [self _fitWidthZoomFactor]; break;
        case PDFZoomModeFitPage:  _zoomFactor = [self _fitPageZoomFactor];  break;
        case PDFZoomModeFixed:
            _zoomFactor = [self _zoomFactorForLevelIndex:_zoomLevelIndex];
            break;
    }
}

/** The page that a fit mode has to fit: the one shown, or in Continuous, where
 *  all have the same zoom, one as large as any of them. */
- (NSSize)_pageSizeToFit
{
    return (_viewMode == PDFViewModeContinuous)
           ? [_pdfDocument largestPageSize]
           : [_pdfDocument pageSizeAtIndex:_currentPage];
}

/** The view that shows the document in the present mode. */
- (NSView *)_documentView
{
    return (_viewMode == PDFViewModeContinuous) ? (NSView *)_continuousView
                                                : (NSView *)_pageView;
}

/** Shows the document with the present zoom, at the place where it was. */
- (void)_redrawDocument
{
    if (_viewMode == PDFViewModeContinuous) {
        [self _layoutContinuousView];   /* it keeps the selection itself */
        return;
    }

    NSRect  selection = [_pageView selectionRect];
    CGFloat before    = [[_pageView pageImage] size].width;
    [self _renderCurrentPage];
    if (!NSIsEmptyRect(selection) && before > 0.0) {
        /* The selection stays on the same words. */
        CGFloat scale = [[_pageView pageImage] size].width / before;
        [_pageView setHighlights:nil activeIndex:-1];   /* as on selecting them */
        [_pageView setSelectionRect:
            NSMakeRect(NSMinX(selection)  * scale, NSMinY(selection)   * scale,
                       NSWidth(selection) * scale, NSHeight(selection) * scale)];
    }
}

/* The next two move the document themselves, so the page in the middle of the
 * window must not become the current one meanwhile: see _scrollViewDidScroll: */

- (void)_layoutContinuousView
{
    _movingDocument = YES;
    [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
    _movingDocument = NO;
}

- (void)_scrollContinuousViewToPage:(NSInteger)index
{
    _movingDocument = YES;
    [_continuousView scrollToPageIndex:index];
    _movingDocument = NO;
}

- (void)_applyZoomIndex:(NSInteger)idx
{
    if (idx < 0 || idx >= kZoomLevelCount) return;

    _zoomLevelIndex = idx;
    [self _applyZoomMode:PDFZoomModeFixed];
}

/* The cache is not emptied: its images are kept by width, so those of the
 * other zooms stay ready for when the user goes back to them. */
- (void)_applyZoomMode:(PDFZoomMode)mode
{
    _zoomMode = mode;
    [self _updateZoomFactor];
    [self _syncZoomPopup];
    [self _redrawDocument];
}

- (IBAction)zoomIn:(id)sender
{
    /* The first level above the present zoom, which in the fit modes is
     * between two of them. */
    CGFloat now = _zoomFactor * 1.001;
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        if ([self _zoomFactorForLevelIndex:i] > now) {
            [self _applyZoomIndex:i];
            return;
        }
    }
}

- (IBAction)zoomOut:(id)sender
{
    CGFloat now = _zoomFactor * 0.999;
    for (NSInteger i = kZoomLevelCount - 1; i >= 0; i--) {
        if ([self _zoomFactorForLevelIndex:i] < now) {
            [self _applyZoomIndex:i];
            return;
        }
    }
}

- (IBAction)zoomReset:(id)sender
{
    [self _applyZoomIndex:kDefaultZoomIndex];
}

/** Rendering factor for a logical zoom level, including the 100% calibration. */
- (CGFloat)_zoomFactorForLevelIndex:(NSInteger)idx
{
    NSInteger clamped = MAX(0, MIN(idx, kZoomLevelCount - 1));
    return kZoomLevels[clamped] * PDFViewerScaleCalibration();
}

/* ── Edit menu — Find ── */

- (IBAction)performFind:(id)sender
{
    FindPanel *panel = [FindPanel sharedPanel];
    if (![panel isVisible]) {
        [panel center];
    }
    [panel makeKeyAndOrderFront:sender];
    [panel focusSearchField];
}

- (IBAction)findNext:(id)sender
{
    NSString *query = [[FindPanel sharedPanel] searchString];
    if ([query length] == 0) return;

    /* If query changed since last search, start fresh */
    if (_searchResults == nil || ![query isEqualToString:_searchQuery]) {
        [self _runSearchForQuery:query];
        return;
    }

    NSInteger count = (NSInteger)[_searchResults count];
    if (count == 0) return;

    _searchIndex = (_searchIndex + 1) % count;
    [self _applySearchResults];
}

- (IBAction)findPrevious:(id)sender
{
    NSString *query = [[FindPanel sharedPanel] searchString];
    if ([query length] == 0) return;

    if (_searchResults == nil || ![query isEqualToString:_searchQuery]) {
        [self _runSearchForQuery:query];
        return;
    }

    NSInteger count = (NSInteger)[_searchResults count];
    if (count == 0) return;

    _searchIndex = (_searchIndex <= 0) ? count - 1 : _searchIndex - 1;
    [self _applySearchResults];
}

- (void)_forgetSearch
{
    _searchResults = nil;
    _searchQuery   = nil;
    _searchIndex   = -1;
    [_pageView clearHighlightsAndSelection];
    [_continuousView clearHighlightsAndSelection];
}

- (IBAction)clearSearch:(id)sender
{
    [self _forgetSearch];
    [[FindPanel sharedPanel] setStatusText:@""];
}

/* ── Selection — Edit → Copy, Find → Enter Selection and Jump To Selection ── */

- (BOOL)_hasSelection
{
    return (_viewMode == PDFViewModeContinuous)
           ? !NSIsEmptyRect([_continuousView selectionRectInPageCoords])
           : !NSIsEmptyRect([_pageView selectionRect]);
}

/** The words under the selection; nil when there are none. */
- (NSString *)_selectedText
{
    if (![self _hasSelection]) return nil;

    BOOL      continuous = (_viewMode == PDFViewModeContinuous);
    NSInteger index      = continuous ? [_continuousView selectionPageIndex]
                                      : _currentPage;
    NSRect    rect       = continuous ? [_continuousView selectionRectInPageCoords]
                                      : [_pageView selectionRect];

    return [[_pdfDocument pageAtIndex:index] textInRect:rect
                                             zoomFactor:_zoomFactor];
}

- (IBAction)copy:(id)sender
{
    NSString *text = [self _selectedText];
    if ([text length] == 0) {
        NSBeep();   /* what was copied before is left alone */
        return;
    }

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
    [pb setString:text forType:NSStringPboardType];
}

/** Enter Selection: the selected text becomes the one to find. */
- (IBAction)performFindPanelAction:(id)sender
{
    NSString *text = [self _selectedText];
    if ([text length] == 0) {
        NSBeep();
        return;
    }
    [[FindPanel sharedPanel] setSearchString:
        [text stringByReplacingOccurrencesOfString:@"\n" withString:@" "]];
}

/** Jump To Selection: shows the selection, or else the match found last. */
- (IBAction)centerSelectionInVisibleArea:(id)sender
{
    if ([self _hasSelection]) {
        if (_viewMode == PDFViewModeContinuous) {
            [_continuousView scrollSelectionToVisible];
        } else {
            [_pageView scrollSelectionToVisible];
        }
    } else if (_searchIndex >= 0) {
        [self _applySearchResults];
    }
}

/* ── Display menu ── */

- (IBAction)setSinglePageMode:(id)sender
{
    if (_viewMode == PDFViewModeSinglePage) return;

    /* Sync current page from continuous view before switching */
    _currentPage = [_continuousView currentPageIndex];

    _viewMode = PDFViewModeSinglePage;

    /*
     * Install CenteredClipView BEFORE setDocumentView:
     * GNUstep resets the content view when setDocumentView: is called,
     * so we must set our custom clip view first, then attach the document.
     */
    [self _installClipView];
    [[_scrollView contentView]
        setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];
    [_scrollView setDocumentView:_pageContainer];

    [self _updateZoomFactor];
    [self _renderCurrentPage];  /* calls _centerPageView internally */
    [self _updatePageLabel];
    [_thumbnailView selectPageAtIndex:_currentPage];
    [[self window] makeFirstResponder:_pageView];
}

- (IBAction)setContinuousMode:(id)sender
{
    if (_viewMode == PDFViewModeContinuous) return;

    NSInteger pageToShow = _currentPage;

    _viewMode = PDFViewModeContinuous;

    [_scrollView setDocumentView:_continuousView];

    [self _updateZoomFactor];
    [self _layoutContinuousView];
    [self _showHighlights];
    _currentPage = pageToShow;
    [self _scrollContinuousViewToPage:pageToShow];

    [self _updatePageLabel];
    [_thumbnailView selectPageAtIndex:pageToShow];
    [[self window] makeFirstResponder:_continuousView];
}

- (IBAction)toggleThumbnails:(id)sender
{
    /* Ignore toggles while a slide is in progress. */
    if (_thumbnailAnimating) return;

    BOOL showing = !_thumbnailsVisible;
    _animShowing = showing;

    if (showing) {
        [_thumbnailView setHidden:NO];
        [_thumbnailView reloadWithDocument:_pdfDocument];
        [_thumbnailView selectPageAtIndex:_currentPage];

        _thumbnailsVisible  = YES;
        _thumbnailAnimating = YES;
        _thumbSlideProgress = 0.0;     /* panel starts off-screen to the left */

        /* Grow the window ONCE (display:NO so the intermediate auto-resized
         * layout is never drawn). -windowDidResize: lays the document out at
         * its final position first; then we draw that corrected state once. */
        NSWindow *win = [self window];
        [win setFrame:[self _thumbnailTargetFrame:YES] display:NO];
        [[win contentView] displayIfNeeded];
    } else {
        /* Slide the panel out first; the window is shrunk once it's gone. */
        _thumbnailAnimating = YES;
        _thumbSlideProgress = 1.0;     /* starts fully shown */
        /* _thumbnailsVisible stays YES during the slide-out. */
    }

    _animStartTime = [NSDate timeIntervalSinceReferenceDate];
    _thumbAnimTimer =
        [NSTimer scheduledTimerWithTimeInterval:kThumbAnimInterval
                                         target:self
                                       selector:@selector(_thumbnailAnimationTick:)
                                       userInfo:nil
                                        repeats:YES];
}

/* One step of the panel slide. Only the thumbnail view moves; the document and
 * the window are untouched, so just the panel's strip is repainted. */
- (void)_thumbnailAnimationTick:(NSTimer *)timer
{
    NSWindow      *win     = [self window];
    NSTimeInterval elapsed = [NSDate timeIntervalSinceReferenceDate] - _animStartTime;
    CGFloat        p       = (kThumbAnimDuration > 0.0)
                           ? (elapsed / kThumbAnimDuration) : 1.0;
    if (p > 1.0) p = 1.0;

    /* Ease in-out (quad). */
    CGFloat e = (p < 0.5) ? (2.0 * p * p)
                          : (1.0 - ((-2.0 * p + 2.0) * (-2.0 * p + 2.0)) / 2.0);
    _thumbSlideProgress = _animShowing ? e : (1.0 - e);

    CGFloat sideW  = kSidebarWidth;
    CGFloat bodyH  = [_scrollView frame].size.height;
    CGFloat thumbX = -(1.0 - _thumbSlideProgress) * sideW;
    [_thumbnailView setFrame:NSMakeRect(thumbX, 0, sideW, bodyH)];
    [[win contentView] displayIfNeeded];   /* repaints only the panel strip */

    if (p >= 1.0) {
        [timer invalidate];
        _thumbAnimTimer     = nil;
        _thumbnailAnimating = NO;

        if (!_animShowing) {
            /* Panel fully out → hide it and shrink the window ONCE. */
            _thumbnailsVisible = NO;
            [_thumbnailView setHidden:YES];
            [win setFrame:[self _thumbnailTargetFrame:NO] display:NO];
        }

        /* Settle the final layout and recompute Fit Width / Fit Page for the
         * final document area, then draw once. This fixes the page losing its
         * fit / being slightly off-centre after the toggle. */
        [self _layoutSubviews];
        [self _applyFitZoom];
        [[win contentView] setNeedsDisplay:YES];
        [[win contentView] displayIfNeeded];
    }
}

/** Document → Close */
- (IBAction)close:(id)sender
{
    [[self window] performClose:sender];
}

/* ── Menu validation ── */

/* The selectors are compared with sel_isEqual(): in GNUstep two selectors with
 * the same name may be different pointers. */
- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    SEL action = [menuItem action];
    PDFDocument *doc = _pdfDocument;

    if (sel_isEqual(action, @selector(goToFirstPage:)) ||
        sel_isEqual(action, @selector(goToPreviousPage:))) {
        return (doc != nil && _currentPage > 0);
    }

    if (sel_isEqual(action, @selector(goToNextPage:)) ||
        sel_isEqual(action, @selector(goToLastPage:))) {
        return (doc != nil && _currentPage < [doc pageCount] - 1);
    }

    if (sel_isEqual(action, @selector(goBack:))) {
        return (_navHistoryIndex > 0);
    }

    if (sel_isEqual(action, @selector(goForward:))) {
        return (_navHistoryIndex < (NSInteger)[_navHistory count] - 1);
    }

    if (sel_isEqual(action, @selector(zoomFitWidth:))) {
        [menuItem setState:(_zoomMode == PDFZoomModeFitWidth) ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (sel_isEqual(action, @selector(zoomFitPage:))) {
        [menuItem setState:(_zoomMode == PDFZoomModeFitPage) ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (sel_isEqual(action, @selector(copy:)) ||
        sel_isEqual(action, @selector(performFindPanelAction:))) {
        return [self _hasSelection];
    }

    if (sel_isEqual(action, @selector(centerSelectionInVisibleArea:))) {
        return ([self _hasSelection] || _searchIndex >= 0);
    }

    if (sel_isEqual(action, @selector(findNext:)) ||
        sel_isEqual(action, @selector(findPrevious:))) {
        return (doc != nil);
    }

    if (sel_isEqual(action, @selector(toggleThumbnails:))) {
        [menuItem setTitle:_thumbnailsVisible
                            ? @"Hide Thumbnails"
                            : @"Show Thumbnails"];
        return (doc != nil);
    }

    if (sel_isEqual(action, @selector(setSinglePageMode:))) {
        [menuItem setState:(_viewMode == PDFViewModeSinglePage)
                           ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (sel_isEqual(action, @selector(setContinuousMode:))) {
        [menuItem setState:(_viewMode == PDFViewModeContinuous)
                           ? NSOnState : NSOffState];
        return (doc != nil);
    }

    return YES;
}

/* ── Private — search ── */

- (void)_runSearchForQuery:(NSString *)query
{
    PDFDocument *doc = _pdfDocument;
    if (doc == nil) return;

    NSInteger pageCount = [doc pageCount];
    NSMutableArray *allResults = [NSMutableArray array];

    /* Search all pages — collect {pageIndex, rect} dictionaries */
    for (NSInteger p = 0; p < pageCount; p++) {
        PDFPage *page = [doc pageAtIndex:p];
        if (page == nil) continue;

        /* In points, so that they are good for any zoom */
        NSArray *rects = [page findText:query zoomFactor:1.0];
        for (NSValue *rectVal in rects) {
            [allResults addObject:@{
                @"page" : @(p),
                @"rect" : rectVal,
            }];
        }
    }

    _searchResults = [allResults copy];
    _searchQuery   = [query copy];
    NSInteger count = (NSInteger)[_searchResults count];

    if (count == 0) {
        _searchIndex = -1;
        [[FindPanel sharedPanel] setStatusText:@"No matches found."];
        [self _showHighlights];
        return;
    }

    /* Start from first result on or after the current page */
    _searchIndex = 0;
    for (NSInteger i = 0; i < count; i++) {
        NSInteger p = [_searchResults[i][@"page"] integerValue];
        if (p >= _currentPage) {
            _searchIndex = i;
            break;
        }
    }

    [self _applySearchResults];
}

- (void)_applySearchResults
{
    NSInteger total = (NSInteger)[_searchResults count];
    if (total == 0 || _searchIndex < 0) return;

    NSDictionary *active = _searchResults[(NSUInteger)_searchIndex];
    NSInteger targetPage = [active[@"page"] integerValue];

    [[FindPanel sharedPanel] setStatusText:
        [NSString stringWithFormat:@"Match %ld of %ld",
         (long)(_searchIndex + 1), (long)total]];

    if (_viewMode == PDFViewModeSinglePage) {
        if (targetPage != _currentPage) {
            [self _goToPagePushingHistory:targetPage];
        }
        [self _showHighlights];
        [_pageView scrollActiveHighlightToVisible];

    } else {
        /* Continuous mode — navigate and draw highlight overlays */
        if (targetPage != _currentPage) {
            [self _recordJumpToPage:targetPage];
            _currentPage = targetPage;
            [self _updatePageLabel];
            if (_thumbnailsVisible) {
                [_thumbnailView selectPageAtIndex:targetPage];
            }
        }
        [self _showHighlights];
        [_continuousView scrollActiveSearchResultToVisible];
    }
}

/** Gives the visible view the matches it has to mark, at the current zoom;
 *  in Single Page, only those of the page that is shown. */
- (void)_showHighlights
{
    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView setSearchResults:_searchResults
                              activeIndex:_searchIndex];
        return;
    }

    NSMutableArray *rects  = [NSMutableArray array];
    NSInteger       active = -1;
    NSInteger       idx    = 0;

    for (NSDictionary *result in _searchResults) {
        if ([result[@"page"] integerValue] == _currentPage) {
            NSRect r = [result[@"rect"] rectValue];
            if (idx == _searchIndex) active = (NSInteger)[rects count];
            [rects addObject:[NSValue valueWithRect:
                NSMakeRect(r.origin.x   * _zoomFactor, r.origin.y    * _zoomFactor,
                           r.size.width * _zoomFactor, r.size.height * _zoomFactor)]];
        }
        idx++;
    }
    [_pageView setHighlights:([rects count] > 0 ? rects : nil) activeIndex:active];
}


/* NSWindowController only does this for windows it loaded itself from a nib,
 * and this one takes its window from Document.gorm later (see awakeFromNib). */
- (void)synchronizeWindowTitleWithDocumentName
{
    NSDocument *document = [self document];
    if (document == nil) return;

    NSString *file = [document fileName];
    if (file != nil) {
        [[self window] setRepresentedFilename:file];
    }
    [[self window] setTitle:
        [self windowTitleForDocumentDisplayName:[document displayName]]];
}

- (NSString *)windowTitleForDocumentDisplayName:(NSString *)name
{
    return name;
}

/* ── NSWindowDelegate ── */

- (void)_layoutSubviews
{
    NSView  *content    = [[self window] contentView];
    NSRect   bounds     = [content bounds];
    CGFloat  fullWidth  = bounds.size.width;
    CGFloat  fullHeight = bounds.size.height;

    /* ── NavBar NSBox: centered horizontally, 2px from top ── */
    CGFloat navBottom = fullHeight - [self _navbarHeight] - 2.0;   /* fallback if _navbar is nil */
    if (_navbar != nil) {
        CGFloat navW = [_navbar frame].size.width;
        CGFloat navH = [_navbar frame].size.height;
        CGFloat navX = floor((fullWidth - navW) / 2.0);
        CGFloat navY = fullHeight - navH - 2.0;
        [_navbar setFrame:NSMakeRect(navX, navY, navW, navH)];
        [_navbar setAutoresizingMask:NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin];
        navBottom = navY;
    }

    /* ── Separator line: spans full width, 2px below the navbar ── */
    CGFloat sepH = 2.0;
    CGFloat sepY = navBottom - 2.0 - sepH;   /* 2px gap between navbar and line */
    if (_separatorLine != nil) {
        [_separatorLine setFrame:NSMakeRect(0, sepY, fullWidth, sepH)];
        [_separatorLine setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    }

    /* ── Body height: from y=0 to just below the separator ── */
    CGFloat bodyH = MAX(sepY, 0.0);

    if ((_thumbnailsVisible || _thumbnailAnimating) && _thumbnailView != nil) {
        CGFloat sideW = MIN(kSidebarWidth, fullWidth);
        CGFloat docW  = MAX(fullWidth - sideW, 0.0);

        /* The document occupies the right region at a fixed width. During the
         * slide ONLY the thumbnail panel moves (its left edge travels between
         * -sideW and 0), so the document and the rest of the window are never
         * redrawn — that's what avoids the flicker. */
        CGFloat shown  = _thumbnailAnimating ? _thumbSlideProgress : 1.0;
        CGFloat thumbX = -(1.0 - shown) * sideW;

        [_thumbnailView setFrame:NSMakeRect(thumbX, 0, sideW, bodyH)];
        [_thumbnailView setHidden:NO];

        [_scrollView setFrame:NSMakeRect(sideW, 0, docW, bodyH)];
    } else {
        if (_thumbnailView != nil) {
            [_thumbnailView setHidden:YES];
        }
        [_scrollView setFrame:NSMakeRect(0, 0, fullWidth, bodyH)];
    }

    [_scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

    /* During the sidebar slide the document size is unchanged (frozen width),
     * so skip the expensive re-center / continuous reload on every step. */
    if (!_thumbnailAnimating) {
        /* Re-center / re-layout the document for the new scroll view size */
        if (_viewMode == PDFViewModeSinglePage) {
            [self _centerPageView];
        } else {
            /* Continuous mode: reload so pages re-center horizontally
             * within the new scroll view width */
            [self _layoutContinuousView];
        }
    }
}

- (void)windowDidResize:(NSNotification *)notification
{
    [self _layoutSubviews];   /* repositions navbar, scrollView, thumbnails, centers page */
    if (!_thumbnailAnimating) {
        [self _applyFitZoom];  /* recalculates zoom if in Fit Width / Fit Page mode */
    }
}

- (void)windowDidBecomeKey:(NSNotification *)notification
{
    /* Restore keyboard focus to the document view when window gains focus */
    if (_pdfDocument == nil) return;
    if ([[self window] firstResponder] != [self _documentView]) {
        [[self window] makeFirstResponder:[self _documentView]];
    }
}

/* ── ThumbnailViewDelegate ── */

- (void)thumbnailView:(id)tv didSelectPageAtIndex:(NSInteger)index
{
    [self _goToPagePushingHistory:index];
}

/* ── Private ── */

- (void)_goToPage:(NSInteger)index
{
    PDFDocument *doc = _pdfDocument;
    if (doc == nil) return;

    NSInteger clamped = MAX(0, MIN(index, [doc pageCount] - 1));
    if (clamped == _currentPage) return;

    _currentPage = clamped;

    if (_viewMode == PDFViewModeContinuous) {
        [self _scrollContinuousViewToPage:_currentPage];
    } else {
        [self _updateZoomFactor];   /* in the fit modes, for the size of this page */
        [self _renderCurrentPage];
        [self _scrollToTopOfPage];
    }

    [self _updatePageLabel];

    if (_thumbnailsVisible) {
        [_thumbnailView selectPageAtIndex:_currentPage];
    }
}

- (void)_renderCurrentPage
{
    PDFPage *page = [_pdfDocument pageAtIndex:_currentPage];
    if (page == nil) return;

    CGFloat targetWidth = [page pointSize].width * _zoomFactor;
    if (targetWidth <= 0.0) return;

    [_pageView setPageImage:
        [[PDFPageCache sharedCache] imageForPage:page width:targetWidth]];
    [self _showHighlights];   /* those of this page, at this zoom */

    /* Centre the page within the scroll view's visible area.
     * We resize the PDFPageView to exactly match the image,
     * then set the scroll view's document to a container view
     * that is at least as large as the clip view, with the
     * page view positioned at the centre.
     *
     * This is the same approach PDFContinuousView uses and is
     * the only reliable way to centre content in GNUstep's NSScrollView.
     */
    [self _centerPageView];
}

- (void)_centerPageView
{
    NSSize  imageSize = (_pageView.pageImage != nil)
                        ? [_pageView.pageImage size]
                        : NSMakeSize(0, 0);

    /* Visible area of the scroll view, once it has the scrollers it needs. */
    [_scrollView showScrollersForDocumentSize:imageSize];
    NSSize clip = [[_scrollView contentView] bounds].size;

    /* Container is exactly the visible area when the page fits, or the page
     * size when it overflows. A 1px epsilon avoids a spurious scroller from
     * sub-pixel rounding. */
    const CGFloat eps = 1.0;
    CGFloat contW = (imageSize.width  > clip.width  + eps) ? imageSize.width  : clip.width;
    CGFloat contH = (imageSize.height > clip.height + eps) ? imageSize.height : clip.height;

    CGFloat pageX = floor((contW - imageSize.width)  / 2.0);
    CGFloat pageY = floor((contH - imageSize.height) / 2.0);

    [_pageContainer setFrameSize:NSMakeSize(contW, contH)];
    [_pageView      setFrame:NSMakeRect(pageX, pageY,
                                        imageSize.width, imageSize.height)];

    [_pageContainer setNeedsDisplay:YES];
}

/** Single Page: a page that does not fit is shown from its beginning. */
- (void)_scrollToTopOfPage
{
    [_pageContainer scrollPoint:
        NSMakePoint(NSMinX([_pageContainer visibleRect]), 0.0)];
}

- (void)_updatePageLabel
{
    PDFDocument *doc   = _pdfDocument;
    NSInteger    total = (doc != nil) ? [doc pageCount] : 0;

    if (_pageField != nil) {
        [_pageField setStringValue:
            [NSString stringWithFormat:@"%ld", (long)(_currentPage + 1)]];
    }

    if (_totalLabel != nil) {
        [_totalLabel setTitle:
            [NSString stringWithFormat:@"of %ld", (long)total]];
    }
}


/** Selects the popup item tagged with a fit mode (Fit Width / Fit Page). */
- (void)_selectZoomPopupForMode:(PDFZoomMode)mode
{
    NSInteger count = (NSInteger)[[_zoomPopup itemArray] count];
    for (NSInteger i = 0; i < count; i++) {
        if ([[_zoomPopup itemAtIndex:i] tag] == mode) {
            [_zoomPopup selectItemAtIndex:i];
            return;
        }
    }
}

/** Makes the popup show the zoom in use. */
- (void)_syncZoomPopup
{
    if (_zoomMode == PDFZoomModeFixed) {
        [_zoomPopup selectItemAtIndex:_zoomLevelIndex];
    } else {
        [self _selectZoomPopupForMode:_zoomMode];
    }
}

- (CGFloat)_navbarHeight
{
    return (_navbar != nil) ? [_navbar frame].size.height : kDefaultNavbarHeight;
}

/**
 * Sizes the document window to the current page's aspect ratio at
 * kWindowHeightFraction of the available screen height (excluding menu bar and dock, and leaving
 * room at the bottom for minimised apps), with the
 * width proportional to that height. Combined with Fit Page this lets the
 * page fill the window with little wasted space — mirroring how Preview
 * opens documents — so manual resizing is rarely needed.
 */
- (void)_sizeWindowToPage
{
    NSWindow *win = [self window];
    if (win == nil || _pdfDocument == nil) return;

    NSSize page = [_pdfDocument pageSizeAtIndex:_currentPage];
    if (page.width <= 0.0 || page.height <= 0.0) return;

    NSScreen *screen = [win screen];
    if (screen == nil) screen = [NSScreen mainScreen];
    if (screen == nil) return;
    NSRect visible = [screen visibleFrame];

    /* Height of the toolbar strip sitting above the page area (read from the
     * actual navbar, not a fixed value). */
    CGFloat navbarH = [self _navbarHeight];

    /* Content height when the frame uses kWindowHeightFraction of the
     * visible height, leaving room at the bottom for minimised apps. */
    CGFloat targetFrameH = visible.size.height * kWindowHeightFraction;
    NSRect targetFrame   = NSMakeRect(0.0, 0.0, visible.size.width, targetFrameH);
    NSRect targetContent = [win contentRectForFrameRect:targetFrame];
    CGFloat pageAreaH    = targetContent.size.height - navbarH;
    if (pageAreaH < 120.0) pageAreaH = targetContent.size.height;

    /* Width proportional to the page's aspect ratio. */
    CGFloat aspect    = page.width / page.height;
    CGFloat pageAreaW = pageAreaH * aspect;

    NSRect content = NSMakeRect(0.0, 0.0, pageAreaW, pageAreaH + navbarH);

    /* If the thumbnail sidebar is showing, widen the window by its width so
     * the document area still matches the page (the sidebar doesn't shrink
     * the document). */
    if (_thumbnailsVisible) {
        content.size.width += kSidebarWidth;
        _sidebarShift  = kSidebarWidth;   /* for when it is hidden */
        _sidebarGrowth = kSidebarWidth;
    }

    NSRect frame   = [win frameRectForContentRect:content];

    /* Never exceed the visible screen area; honour the window minimum. */
    NSSize minSize = [win minSize];
    frame.size.width  = MAX(minSize.width,  MIN(frame.size.width,  visible.size.width));
    frame.size.height = MAX(minSize.height, MIN(frame.size.height, visible.size.height));

    /* Position: restore the last saved location if we have one; otherwise
     * centre horizontally and align to the top of the visible area. */
    NSString *savedOrigin = [[NSUserDefaults standardUserDefaults]
                                stringForKey:kWindowOriginKey];
    if (savedOrigin != nil && [savedOrigin length] > 0) {
        frame.origin = NSPointFromString(savedOrigin);
    } else {
        frame.origin.x = visible.origin.x + (visible.size.width  - frame.size.width) / 2.0;
        frame.origin.y = visible.origin.y + (visible.size.height - frame.size.height);
    }

    /* Keep the window fully within the visible area. */
    if (frame.origin.x < visible.origin.x) frame.origin.x = visible.origin.x;
    if (frame.origin.y < visible.origin.y) frame.origin.y = visible.origin.y;
    if (NSMaxX(frame) > NSMaxX(visible))   frame.origin.x = NSMaxX(visible) - frame.size.width;
    if (NSMaxY(frame) > NSMaxY(visible))   frame.origin.y = NSMaxY(visible) - frame.size.height;

    frame.origin = [self _freeOriginForFrame:frame visibleArea:visible];

    [win setFrame:frame display:YES];
    _openedOrigin = [win frame].origin;
}

/** The origin of the frame, moved down and to the right as many times as needed
 *  for the window not to cover exactly that of another document. */
- (NSPoint)_freeOriginForFrame:(NSRect)frame visibleArea:(NSRect)visible
{
    const CGFloat step = 20.0;
    NSInteger     max  = (NSInteger)[[NSApp windows] count];
    NSRect        r    = frame;

    for (NSInteger tries = 0; tries <= max; tries++) {
        BOOL taken = NO;
        for (NSWindow *other in [NSApp windows]) {
            if (other == [self window] || ![other isVisible] ||
                ![[other windowController] isKindOfClass:[WindowController class]]) continue;
            NSRect o = [other frame];
            if (fabs(NSMinX(o) - NSMinX(r)) < step / 2.0 &&
                fabs(NSMaxY(o) - NSMaxY(r)) < step / 2.0) {
                taken = YES;
                break;
            }
        }
        if (!taken) return r.origin;

        r.origin.x += step;
        r.origin.y  = MAX(r.origin.y - step, NSMinY(visible));
        if (NSMaxX(r) > NSMaxX(visible)) r.origin.x = NSMinX(visible);
    }
    return frame.origin;
}

/**
 * Computes the window frame to use when the thumbnail panel is shown (grown by
 * the sidebar width, toward the left so the document stays put) or hidden
 * (shrunk back), clamped to the visible screen area. Does not move the window.
 */
- (NSRect)_thumbnailTargetFrame:(BOOL)showing
{
    NSWindow *win = [self window];
    NSScreen *screen = [win screen];
    if (screen == nil) screen = [NSScreen mainScreen];
    NSRect visible = (screen != nil) ? [screen visibleFrame] : [win frame];

    NSRect   frame = [win frame];

    if (showing) {
        NSRect before = frame;
        frame.origin.x   -= kSidebarWidth;   /* grow toward the left (where the sidebar is) */
        frame.size.width += kSidebarWidth;

        if (frame.origin.x < visible.origin.x) {
            frame.origin.x = visible.origin.x;
        }
        if (NSMaxX(frame) > NSMaxX(visible)) {
            frame.size.width = NSMaxX(visible) - frame.origin.x;
        }
        /* There may not have been room for all of it. */
        _sidebarShift  = before.origin.x - frame.origin.x;
        _sidebarGrowth = frame.size.width - before.size.width;
    } else {
        frame.origin.x   += _sidebarShift;   /* undo what showing it did */
        frame.size.width -= _sidebarGrowth;

        CGFloat minW = [win minSize].width;
        if (frame.size.width < minW) {
            frame.size.width = minW;
        }
    }
    return frame;
}

- (void)_scrollViewDidScroll:(NSNotification *)note
{
    if (_viewMode != PDFViewModeContinuous || _movingDocument) return;

    NSInteger page = [_continuousView currentPageIndex];
    if (page == _currentPage) return;

    _currentPage = page;
    [self _updatePageLabel];
    if (_thumbnailsVisible && _pdfDocument != nil) {
        [_thumbnailView selectPageAtIndex:_currentPage];
    }
}

/* ── Private — initial open state & persistence ── */

/**
 * Decides which page and view mode to use when the window first appears,
 * honouring the "Start on the last viewed page" and
 * "Opening for the first time: Show as" preferences.
 */
- (void)_determineInitialStateForDocument:(id)document
{
    NSUserDefaults *d   = [NSUserDefaults standardUserDefaults];
    PDFDocument    *pdf = [(PDFViewerDocument *)document pdfDocument];
    NSString       *path = (pdf != nil) ? [pdf filePath] : nil;

    /* View mode is governed solely by the "Opening for the first time"
     * preference, which is stored in the user defaults. The Display-menu
     * toggles change the live view only and are intentionally NOT persisted,
     * so the preference always takes precedence when a document is opened. */
    _viewMode = (PDFViewMode)[d integerForKey:PDFViewerFirstTimeViewModeKey];
    if (_viewMode != PDFViewModeSinglePage &&
        _viewMode != PDFViewModeContinuous) {
        _viewMode = PDFViewModeSinglePage;
    }

    /* Restore the last viewed page only (when "Start on the last viewed
     * page" is enabled). */
    _pendingInitialPage = 0;
    if ([d boolForKey:PDFViewerRestoreLastPageKey] && path != nil) {
        NSDictionary *state = [self _savedStateForPath:path];
        if (state != nil) {
            _pendingInitialPage = [state[@"page"] integerValue];
        }
    }

    /* Restore the global UI state saved on the last close: thumbnail sidebar
     * visibility and zoom (mode + fixed level). Not per-document, and the
     * view mode is deliberately excluded (the preference above governs it). */
    _thumbnailsVisible = [d boolForKey:kThumbnailsVisibleKey];

    if ([d objectForKey:kZoomModeKey] != nil) {
        PDFZoomMode m = (PDFZoomMode)[d integerForKey:kZoomModeKey];
        if (m == PDFZoomModeFixed || m == PDFZoomModeFitWidth ||
            m == PDFZoomModeFitPage) {
            _zoomMode = m;
        }
        NSInteger idx = [d integerForKey:kZoomLevelIndexKey];
        if (idx >= 0 && idx < kZoomLevelCount) {
            _zoomLevelIndex = idx;
        }
    } else {
        /* First ever run: open in Fit Page. */
        _zoomMode = PDFZoomModeFitPage;
    }
}

- (NSDictionary *)_savedStateForPath:(NSString *)path
{
    if (path == nil) return nil;
    NSDictionary *all = [[NSUserDefaults standardUserDefaults]
                            dictionaryForKey:kDocumentStateKey];
    id entry = all[path];
    return [entry isKindOfClass:[NSDictionary class]] ? entry : nil;
}

/** Records the last viewed page for this document so it can be restored on
 *  the next open. The view mode is deliberately not stored — it always comes
 *  from the "Opening for the first time" preference. No-op when
 *  "Start on the last viewed page" is disabled. */
- (void)_saveDocumentState
{
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (![d boolForKey:PDFViewerRestoreLastPageKey]) return;

    NSString *path = (_pdfDocument != nil) ? [_pdfDocument filePath] : nil;
    if (path == nil) return;

    NSMutableDictionary *all = [[d dictionaryForKey:kDocumentStateKey] mutableCopy];
    if (all == nil) {
        all = [NSMutableDictionary dictionary];
    }
    all[path] = @{ @"page"   : @(_currentPage),
                   @"closed" : @([NSDate timeIntervalSinceReferenceDate]) };
    while ([all count] > kMaxDocumentStates) {
        /* Those without a time were saved by an earlier version: they go first. */
        NSString *oldest     = nil;
        double    oldestTime = 0.0;
        for (NSString *key in all) {
            id     entry = all[key];
            double time  = [entry isKindOfClass:[NSDictionary class]]
                         ? [entry[@"closed"] doubleValue] : 0.0;
            if (oldest == nil || time < oldestTime) {
                oldest     = key;
                oldestTime = time;
            }
        }
        [all removeObjectForKey:oldest];
    }
    [d setObject:all forKey:kDocumentStateKey];
}

/**
 * Reacts to the user applying Preferences. Only the 100% scale calibration
 * changes how an already-open document renders, so recompute the rendering
 * factor for the active zoom and redraw.
 */
- (void)_preferencesDidChange:(NSNotification *)note
{
    if (_pdfDocument == nil) return;

    [self _updateZoomFactor];
    [self _redrawDocument];
}

- (void)windowWillClose:(NSNotification *)notification
{
    if (_thumbAnimTimer != nil) {
        [_thumbAnimTimer invalidate];
        _thumbAnimTimer     = nil;
        _thumbnailAnimating = NO;
    }
    [self _saveDocumentState];
    [self _saveWindowOrigin];
    [self _saveUIState];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

/** Saves the global UI state restored on the next launch: thumbnail sidebar
 *  visibility and zoom (mode + fixed level). The view mode is intentionally
 *  not saved — it is governed by the "first-time view mode" preference. */
- (void)_saveUIState
{
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:_thumbnailsVisible forKey:kThumbnailsVisibleKey];
    [d setInteger:_zoomMode       forKey:kZoomModeKey];
    [d setInteger:_zoomLevelIndex forKey:kZoomLevelIndexKey];
}

/** Remembers the current window position so the next document opens there. */
- (void)windowDidMove:(NSNotification *)notification
{
    [self _saveWindowOrigin];
}

- (void)_saveWindowOrigin
{
    NSWindow *win = [self window];
    if (win == nil) return;
    /* Only a place chosen by the user is remembered, and not the one where the window
     * was opened: that may be to leave another document in view, and the window
     * manager may shift it one pixel, which would add up each time. */
    if (!_moved) {
        NSPoint origin = [win frame].origin;
        if (fabs(origin.x - _openedOrigin.x) < 3.0 &&
            fabs(origin.y - _openedOrigin.y) < 3.0) return;
        _moved = YES;
    }
    /* Store the actual window position. The thumbnail sidebar visibility is
     * persisted too, so on reopen the window is rebuilt with the matching
     * width and the document lands in the same place — no sidebar adjustment
     * needed here. */
    [[NSUserDefaults standardUserDefaults]
        setObject:NSStringFromPoint([win frame].origin)
           forKey:kWindowOriginKey];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
