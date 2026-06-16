/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "WindowController.h"
#import "PDFViewerDocument.h"
#import "../Application/PDFViewerController.h"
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

/** NSUserDefaults key: maps a PDF file path → @{ @"page": n } so
 *  "Start on the last viewed page" can restore the last position. */
static NSString *const kDocumentStateKey = @"PDFViewerDocumentState";

/** NSUserDefaults key: last window position (NSStringFromPoint), restored
 *  when a document opens. */
static NSString *const kWindowOriginKey = @"PDFViewerWindowOrigin";

/* ── Private method declarations ─────────────────────────────────── */

@interface WindowController ()
- (void)_buildUI;
- (void)_configureGORMOutlets;
- (void)_layoutSubviews;
- (void)awakeFromNib;
- (void)_goToPage:(NSInteger)index;
- (void)_goToPagePushingHistory:(NSInteger)index;
- (void)_renderCurrentPage;
- (void)_updatePageLabel;
- (void)_selectZoomPopupForFactor:(CGFloat)factor;
- (void)_selectZoomPopupForMode:(PDFZoomMode)mode;
- (void)_sizeWindowToPage;
- (CGFloat)_navbarHeight;
- (NSRect)_thumbnailTargetFrame:(BOOL)showing;
- (void)_thumbnailAnimationTick:(NSTimer *)timer;
- (void)_runSearchForQuery:(NSString *)query;
- (void)_applySearchResults;
- (void)_scrollViewDidScroll:(NSNotification *)note;
- (void)windowDidResize:(NSNotification *)notification;
- (void)windowDidMove:(NSNotification *)notification;
- (void)_saveWindowOrigin;
- (void)_centerPageView;
- (void)showInfoPanel:(id)sender;
- (void)_applyZoomIndex:(NSInteger)idx;
- (NSInteger)_currentZoomIndex;
- (CGFloat)_fitWidthZoomFactor;
- (CGFloat)_fitPageZoomFactor;
- (void)_applyFitZoom;
- (CGFloat)_zoomFactorForLevelIndex:(NSInteger)idx;
- (NSInteger)_levelIndexForZoomFactor:(CGFloat)factor;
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

    /*
     * Build the window first, then pass it to the designated initialiser
     * -initWithWindow: — this is the correct path when not using a nib.
     * Passing nil to -initWithWindowNibName: leaves NSWindowController
     * in an incomplete state in GNUstep.
     */
    /* Create a temporary placeholder window — it will be replaced by
     * the window loaded from Document.gorm in awakeFromNib. */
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

    /* Load Document.gorm — awakeFromNib fires after outlets are connected.
     * The nib contains the real NSPanel which replaces our placeholder window. */
    if (![NSBundle loadNibNamed:@"Document" owner:self]) {
        NSLog(@"[WindowController] ERROR: Could not load Document.gorm");
    }

    /* If the panel is marked "Visible At Launch" in GORM, loading the nib
     * orders it on-screen at its design position. Hide it now — while still
     * in -init, before the run loop draws anything — so it doesn't flash
     * there before -_showAndLoadWindow sizes it and shows it in its final
     * (saved) position. */
    [[self window] orderOut:nil];

    return self;
}

- (void)awakeFromNib
{
    /* awakeFromNib can be called more than once if the nib is loaded
     * multiple times (one per document). Guard against double-init. */
    if (_scrollView != nil) return;

    /* Adopt the nib window — _navbar is always in the nib's panel. */
    NSWindow *nibWindow = (_navbar != nil) ? [_navbar window] : nil;
    if (nibWindow != nil && nibWindow != [self window]) {
        [self setWindow:nibWindow];
        [nibWindow setDelegate:(id)self];
        /* Minimum size derived from the toolbar (so it never clips) plus a
         * minimum visible page area — no arbitrary fixed window size. The
         * open size itself comes from -_sizeWindowToPage (% height,
         * proportional width). */
        CGFloat minW = [_navbar frame].size.width;
        CGFloat minH = [self _navbarHeight] + kMinPageAreaHeight;
        [nibWindow setMinSize:NSMakeSize(minW, minH)];
    }

    [self _buildUI];
    [self _selectZoomPopupForFactor:_zoomFactor];
}

- (void)_buildUI
{
    /* Delegates to _configureGORMOutlets which runs after awakeFromNib
     * ensures all outlets are connected. */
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
    /* Select the popup item matching the current zoom (from preferences) */
    [self _selectZoomPopupForFactor:_zoomFactor];

    /* ── Total-pages label: left-align so "of N" isn't clipped ── */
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

    _scrollView = [[NSScrollView alloc] initWithFrame:docFrame];
    CenteredClipView *clipView =
        [[CenteredClipView alloc] initWithFrame:[[_scrollView contentView] frame]];
    [_scrollView setContentView:clipView];
    [_scrollView setHasHorizontalScroller:YES];
    [_scrollView setHasVerticalScroller:YES];
    [_scrollView setAutohidesScrollers:YES];
    [_scrollView setDrawsBackground:YES];
    [_scrollView setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];
    [_scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    /* Add below navbar in Z-order */
    [content addSubview:_scrollView positioned:NSWindowBelow relativeTo:_navbar];

    _pageContainer = [[GrayContainerView alloc]
                        initWithFrame:[[_scrollView contentView] bounds]];
    [_pageContainer setAutoresizingMask:NSViewNotSizable];

    _pageView = [[PDFPageView alloc] initWithFrame:[_pageContainer bounds]];
    [_pageView setDelegate:(id)self];
    [_pageContainer addSubview:_pageView];

    _continuousView = [[PDFContinuousView alloc]
                        initWithFrame:[[_scrollView contentView] bounds]];

    if (_viewMode == PDFViewModeContinuous) {
        [_scrollView setDocumentView:_continuousView];
    } else {
        [_scrollView setDocumentView:_pageContainer];
    }

    [[_scrollView contentView] setPostsBoundsChangedNotifications:YES];
    [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(_scrollViewDidScroll:)
                   name:NSViewBoundsDidChangeNotification
                 object:[_scrollView contentView]];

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

        /* Size the window to the page's aspect ratio at ~80% of the screen
         * height (Preview-style), then fit the page into it. This runs while
         * the window is still hidden; the navbar chrome metrics come from the
         * loaded nib, so they are valid even before the window is shown. */
        [self _sizeWindowToPage];
        _zoomMode   = PDFZoomModeFitPage;
        _zoomFactor = [self _fitPageZoomFactor];
        [self _selectZoomPopupForMode:PDFZoomModeFitPage];
    } else {
        /* Revert: keep the current position and zoom, clamped. */
        _currentPage = MAX(0, MIN(_currentPage, pageCount - 1));
    }

    [[PDFPageCache sharedCache] invalidateAll];

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        [_thumbnailView reloadWithDocument:_pdfDocument];
        [self _renderCurrentPage];
    }

    [self _updatePageLabel];

    /* Give keyboard focus to the document view immediately after loading
     * so navigation keys work without requiring a click first. */
    NSView *focusView = (_viewMode == PDFViewModeContinuous)
                        ? (NSView *)_continuousView
                        : (NSView *)_pageView;
    [[self window] makeFirstResponder:focusView];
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
    [self _goToPagePushingHistory:[_pageField integerValue] - 1];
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

/**
 * Navigates to a page and records it in the history stack.
 * Truncates any forward history when navigating to a new position.
 */
- (void)_goToPagePushingHistory:(NSInteger)index
{
    PDFDocument *doc = _pdfDocument;
    if (doc == nil) return;

    NSInteger clamped = MAX(0, MIN(index, [doc pageCount] - 1));
    if (clamped == _currentPage) return;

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

    [_navHistory addObject:@(clamped)];
    _navHistoryIndex = (NSInteger)[_navHistory count] - 1;

    /* Cap history at 100 entries */
    while ([_navHistory count] > 100) {
        [_navHistory removeObjectAtIndex:0];
        _navHistoryIndex--;
    }

    [self _goToPage:clamped];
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
        _zoomMode       = PDFZoomModeFixed;
        _zoomLevelIndex = idx;
        _zoomFactor     = [self _zoomFactorForLevelIndex:idx];
        /* No cache wipe: entries are keyed by (document, page, width), so a
         * new zoom renders under a new key and previously rendered levels
         * stay available for instant revisits. NSCache bounds total memory. */

        if (_viewMode == PDFViewModeContinuous) {
            PDFDocument *doc = _pdfDocument;
            [_continuousView loadDocument:doc zoomFactor:_zoomFactor];
            [_continuousView scrollToPageIndex:_currentPage];
        } else {
            [self _renderCurrentPage];
        }
    }
}

- (IBAction)zoomFitWidth:(id)sender
{
    _zoomMode   = PDFZoomModeFitWidth;
    _zoomFactor = [self _fitWidthZoomFactor];
    [[PDFPageCache sharedCache] invalidateAll];

    /* Select "Fit Width" in popup */
    for (NSInteger i = 0; i < (NSInteger)[[_zoomPopup itemArray] count]; i++) {
        if ([[_zoomPopup itemAtIndex:i] tag] == PDFZoomModeFitWidth) {
            [_zoomPopup selectItemAtIndex:i];
            break;
        }
    }

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        [self _renderCurrentPage];
    }
}

- (IBAction)zoomFitPage:(id)sender
{
    _zoomMode   = PDFZoomModeFitPage;
    _zoomFactor = [self _fitPageZoomFactor];
    [[PDFPageCache sharedCache] invalidateAll];

    for (NSInteger i = 0; i < (NSInteger)[[_zoomPopup itemArray] count]; i++) {
        if ([[_zoomPopup itemAtIndex:i] tag] == PDFZoomModeFitPage) {
            [_zoomPopup selectItemAtIndex:i];
            break;
        }
    }

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        [self _renderCurrentPage];
    }
}

- (CGFloat)_fitWidthZoomFactor
{
    if (_pdfDocument == nil) return 1.0;
    NSSize   pageSize  = [_pdfDocument pageSizeAtIndex:_currentPage];
    CGFloat  clipWidth = [[_scrollView contentView] bounds].size.width;
    if (pageSize.width <= 0.0 || clipWidth <= 0.0) return 1.0;
    return clipWidth / pageSize.width;
}

- (CGFloat)_fitPageZoomFactor
{
    if (_pdfDocument == nil) return 1.0;
    NSSize  pageSize = [_pdfDocument pageSizeAtIndex:_currentPage];
    NSSize  clipSize = [[_scrollView contentView] bounds].size;
    if (pageSize.width <= 0.0 || pageSize.height <= 0.0) return 1.0;

    CGFloat scaleW = clipSize.width  / pageSize.width;
    CGFloat scaleH = clipSize.height / pageSize.height;
    return MIN(scaleW, scaleH);
}

- (void)_applyFitZoom
{
    if (_zoomMode == PDFZoomModeFixed) return;

    CGFloat newFactor = (_zoomMode == PDFZoomModeFitWidth)
                        ? [self _fitWidthZoomFactor]
                        : [self _fitPageZoomFactor];

    if (fabs(newFactor - _zoomFactor) < 0.001) return;

    _zoomFactor = newFactor;
    [[PDFPageCache sharedCache] invalidateAll];

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
    } else {
        [self _renderCurrentPage];
    }
}

- (void)_applyZoomIndex:(NSInteger)idx
{
    if (idx < 0 || idx >= kZoomLevelCount) return;

    _zoomMode       = PDFZoomModeFixed;
    _zoomLevelIndex = idx;
    _zoomFactor     = [self _zoomFactorForLevelIndex:idx];
    [_zoomPopup selectItemAtIndex:idx];

    /* No cache wipe — see zoomChanged: keyed by (document, page, width). */

    if (_viewMode == PDFViewModeContinuous) {
        PDFDocument *doc = _pdfDocument;
        [_continuousView loadDocument:doc zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        [self _renderCurrentPage];
    }
}

- (IBAction)zoomIn:(id)sender
{
    NSInteger idx = [self _currentZoomIndex] + 1;
    [self _applyZoomIndex:idx];
}

- (IBAction)zoomOut:(id)sender
{
    NSInteger idx = [self _currentZoomIndex] - 1;
    [self _applyZoomIndex:idx];
}

- (IBAction)zoomReset:(id)sender
{
    [self _applyZoomIndex:kDefaultZoomIndex];
}

- (NSInteger)_currentZoomIndex
{
    /* Find the level matching the current rendering factor (accounting for
     * the 100% calibration). In Fit modes _zoomFactor is non-standard, so
     * fall back to the last known fixed level for stepping. */
    NSInteger idx = [self _levelIndexForZoomFactor:_zoomFactor];
    if (idx >= 0) {
        return idx;
    }
    return _zoomLevelIndex;
}

/** Rendering factor for a logical zoom level, including the 100% calibration. */
- (CGFloat)_zoomFactorForLevelIndex:(NSInteger)idx
{
    NSInteger clamped = MAX(0, MIN(idx, kZoomLevelCount - 1));
    return kZoomLevels[clamped] * PDFViewerScaleCalibration();
}

/** Inverse of -_zoomFactorForLevelIndex: — returns the matching level index,
 *  or -1 when @a factor does not correspond to a standard zoom level. */
- (NSInteger)_levelIndexForZoomFactor:(CGFloat)factor
{
    CGFloat cal = PDFViewerScaleCalibration();
    if (cal <= 0.0) cal = 1.0;
    CGFloat logical = factor / cal;
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        if (fabs(kZoomLevels[i] - logical) < 0.001) {
            return i;
        }
    }
    return -1;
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
    if (_searchResults == nil) {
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

    if (_searchResults == nil) {
        [self _runSearchForQuery:query];
        return;
    }

    NSInteger count = (NSInteger)[_searchResults count];
    if (count == 0) return;

    _searchIndex = (_searchIndex <= 0) ? count - 1 : _searchIndex - 1;
    [self _applySearchResults];
}

- (IBAction)clearSearch:(id)sender
{
    _searchResults = nil;
    _searchIndex = -1;
    [_pageView clearHighlightsAndSelection];
    [_continuousView clearHighlightsAndSelection];
    [[FindPanel sharedPanel] setStatusText:@""];
}

/* ── Edit menu — Copy ── */

- (IBAction)copySelectedText:(id)sender
{
    NSString *text = nil;

    if (_viewMode == PDFViewModeSinglePage) {
        /* Selection rect comes from PDFPageView — handled via delegate below */
        return;
    }

    /* Continuous mode: read selection from PDFContinuousView */
    NSInteger selPage = [_continuousView selectionPageIndex];
    if (selPage < 0) return;

    NSRect selRect = [_continuousView selectionRectInPageCoords];
    if (NSIsEmptyRect(selRect)) return;

    PDFPage *page = [_pdfDocument pageAtIndex:selPage];
    if (page == nil) return;

    text = [page textInRect:selRect zoomFactor:_zoomFactor];
    if ([text length] == 0) return;

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
    [pb setString:text forType:NSStringPboardType];
}

/* PDFPageView calls this when the user finishes a drag-selection (Single Page). */
- (void)pageView:(id)pageView didSelectRect:(NSRect)rect
{
    PDFPage *page = [_pdfDocument pageAtIndex:_currentPage];
    if (page == nil) return;

    NSString *text = [page textInRect:rect zoomFactor:_zoomFactor];
    if ([text length] == 0) return;

    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
    [pb setString:text forType:NSStringPboardType];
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
    CenteredClipView *cv = [[CenteredClipView alloc]
                               initWithFrame:[[_scrollView contentView] frame]];
    [cv setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];
    [_scrollView setContentView:cv];
    [_scrollView setDocumentView:_pageContainer];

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

    PDFDocument *doc = _pdfDocument;
    [_continuousView loadDocument:doc zoomFactor:_zoomFactor];
    [_continuousView scrollToPageIndex:pageToShow];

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

/* ── Menu validation ── */

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    SEL action = [menuItem action];
    PDFDocument *doc = _pdfDocument;

    if (action == @selector(goToFirstPage:) ||
        action == @selector(goToPreviousPage:)) {
        return (doc != nil && _currentPage > 0);
    }

    if (action == @selector(goToNextPage:) ||
        action == @selector(goToLastPage:)) {
        return (doc != nil && _currentPage < [doc pageCount] - 1);
    }

    if (action == @selector(goBack:)) {
        return (_navHistoryIndex > 0);
    }

    if (action == @selector(goForward:)) {
        return (_navHistoryIndex < (NSInteger)[_navHistory count] - 1);
    }

    if (action == @selector(zoomFitWidth:)) {
        [menuItem setState:(_zoomMode == PDFZoomModeFitWidth) ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (action == @selector(zoomFitPage:)) {
        [menuItem setState:(_zoomMode == PDFZoomModeFitPage) ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (action == @selector(findNext:) ||
        action == @selector(findPrevious:)) {
        return (doc != nil);
    }

    if (action == @selector(toggleThumbnails:)) {
        [menuItem setTitle:_thumbnailsVisible
                            ? @"Hide Thumbnails"
                            : @"Show Thumbnails"];
        return (doc != nil);
    }

    if (action == @selector(setSinglePageMode:)) {
        [menuItem setState:(_viewMode == PDFViewModeSinglePage)
                           ? NSOnState : NSOffState];
        return (doc != nil);
    }

    if (action == @selector(setContinuousMode:)) {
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

        NSArray *rects = [page findText:query zoomFactor:_zoomFactor];
        for (NSValue *rectVal in rects) {
            [allResults addObject:@{
                @"page" : @(p),
                @"rect" : rectVal,
            }];
        }
    }

    _searchResults = [allResults copy];
    NSInteger count = (NSInteger)[_searchResults count];

    if (count == 0) {
        _searchIndex = -1;
        [[FindPanel sharedPanel] setStatusText:@"No matches found."];
        [_pageView setHighlights:nil activeIndex:-1];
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

    /* Collect all rects on the target page for highlighting */
    NSMutableArray *pageRects  = [NSMutableArray array];
    NSInteger       activeInPage = 0;
    NSInteger       idx = 0;

    for (NSDictionary *result in _searchResults) {
        if ([result[@"page"] integerValue] == targetPage) {
            [pageRects addObject:result[@"rect"]];
            if (idx == _searchIndex) {
                activeInPage = (NSInteger)[pageRects count] - 1;
            }
        }
        idx++;
    }

    [[FindPanel sharedPanel] setStatusText:
        [NSString stringWithFormat:@"Match %ld of %ld",
         (long)(_searchIndex + 1), (long)total]];

    if (_viewMode == PDFViewModeSinglePage) {
        if (targetPage != _currentPage) {
            [self _goToPagePushingHistory:targetPage];
        }
        [_pageView setHighlights:pageRects activeIndex:activeInPage];
        [_pageView scrollActiveHighlightToVisible];

    } else {
        /* Continuous mode — navigate and draw highlight overlays */
        if (targetPage != _currentPage) {
            _currentPage = targetPage;
            [self _updatePageLabel];
            if (_thumbnailsVisible) {
                [_thumbnailView selectPageAtIndex:targetPage];
            }
        }
        [_continuousView setSearchResults:_searchResults
                              activeIndex:_searchIndex];
        [_continuousView scrollActiveSearchResultToVisible];
    }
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
            [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
            [_continuousView scrollToPageIndex:_currentPage];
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
    NSView *focusView = (_viewMode == PDFViewModeContinuous)
                        ? (NSView *)_continuousView
                        : (NSView *)_pageView;
    if ([[self window] firstResponder] != focusView) {
        [[self window] makeFirstResponder:focusView];
    }
}

/* ── ThumbnailViewDelegate ── */

- (void)thumbnailView:(id)tv didSelectPageAtIndex:(NSInteger)index
{
    if (_viewMode == PDFViewModeContinuous) {
        /* In continuous mode scroll to the selected page without
         * changing the zoom or reloading the document */
        _currentPage = index;
        [_continuousView scrollToPageIndex:index];
        [self _updatePageLabel];
    } else {
        [self _goToPage:index];
    }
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
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        /* Clear search highlights when navigating manually */
        if (_searchResults == nil) {
            [_pageView clearHighlightsAndSelection];
        }
        [self _renderCurrentPage];
    }

    [self _updatePageLabel];

    if (_thumbnailsVisible) {
        [_thumbnailView selectPageAtIndex:_currentPage];
    }
}

- (void)_renderCurrentPage
{
    /* Get PDFDocument directly from the PDFViewerDocument.
     * _pdfDocument ivar may be nil if this is GNUstep's duplicate empty
     * WindowController — fall back to reading from the document object. */
    PDFDocument *doc = _pdfDocument;
    if (doc == nil) {
        doc = [(PDFViewerDocument *)[self document] pdfDocument];
        if (doc == nil) {
                    return;
        }
        /* Cache it for future calls */
        _pdfDocument = doc;
    }

    PDFPage *page = [doc pageAtIndex:_currentPage];
    if (page == nil) {
            return;
    }

    NSSize  pgSize      = [doc pageSizeAtIndex:_currentPage];
    CGFloat targetWidth = pgSize.width * _zoomFactor;

    if (targetWidth <= 0.0) {
            return;
    }

    NSImage *image =
        [[PDFPageCache sharedCache] cachedImageForPage:page width:targetWidth];

    if (image == nil) {
        image = [page renderAtWidth:targetWidth];
        if (image != nil) {
            [[PDFPageCache sharedCache] cacheImage:image
                                           forPage:page
                                             width:targetWidth];
        }
    }

    [_pageView setPageImage:image];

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

    /* Visible area of the scroll view. We read the clip view bounds directly;
     * with autohidesScrollers:YES the scroll view manages scroller visibility
     * itself, so we must NOT toggle scrollers here (doing so mid-layout can
     * leave a view briefly detached from the hierarchy and crash in
     * convertRect: during the next display pass). */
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


- (void)_selectZoomPopupForFactor:(CGFloat)factor
{
    NSInteger idx = [self _levelIndexForZoomFactor:factor];
    [_zoomPopup selectItemAtIndex:(idx >= 0) ? idx : kDefaultZoomIndex];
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

- (CGFloat)_navbarHeight
{
    return (_navbar != nil) ? [_navbar frame].size.height : kDefaultNavbarHeight;
}

/**
 * Sizes the document window to the first page's aspect ratio at ~80% of
 * the available screen height (excluding menu bar and dock, and leaving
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

    [win setFrame:frame display:YES];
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
    CGFloat  delta = kSidebarWidth;

    if (showing) {
        frame.origin.x   -= delta;   /* grow toward the left (where the sidebar is) */
        frame.size.width += delta;

        if (frame.origin.x < visible.origin.x) {
            frame.origin.x = visible.origin.x;
        }
        if (NSMaxX(frame) > NSMaxX(visible)) {
            frame.size.width = NSMaxX(visible) - frame.origin.x;
        }
    } else {
        frame.origin.x   += delta;   /* restore previous position/width */
        frame.size.width -= delta;

        CGFloat minW = [win minSize].width;
        if (frame.size.width < minW) {
            frame.size.width = minW;
        }
    }
    return frame;
}

- (void)_scrollViewDidScroll:(NSNotification *)note
{
    if (_viewMode != PDFViewModeContinuous) return;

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
    all[path] = @{ @"page" : @(_currentPage) };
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

    if (_zoomMode == PDFZoomModeFixed) {
        _zoomFactor = [self _zoomFactorForLevelIndex:_zoomLevelIndex];
    } else if (_zoomMode == PDFZoomModeFitWidth) {
        _zoomFactor = [self _fitWidthZoomFactor];
    } else {
        _zoomFactor = [self _fitPageZoomFactor];
    }

    [[PDFPageCache sharedCache] invalidateAll];

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:_currentPage];
    } else {
        [self _renderCurrentPage];
    }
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
    [[NSUserDefaults standardUserDefaults] synchronize];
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
    NSPoint origin = [win frame].origin;
    /* When the sidebar is showing the window was grown leftward by
     * kSidebarWidth; store the position as if it were hidden, so reopening
     * (sidebar hidden by default) lands the document where the user left it. */
    if (_thumbnailsVisible) {
        origin.x += kSidebarWidth;
    }
    [[NSUserDefaults standardUserDefaults]
        setObject:NSStringFromPoint(origin)
           forKey:kWindowOriginKey];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
