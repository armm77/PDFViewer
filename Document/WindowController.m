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

static NSString *const kViewModeKey = @"PDFViewerViewMode";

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

static const CGFloat kSidebarWidth    = 120.0;
static const CGFloat kNavbarHeight    =  36.0;
static const CGFloat kSeparatorHeight =   1.0;

static NSRect
InitialWindowFrame(void)
{
    NSRect screen = [[NSScreen mainScreen] visibleFrame];
    CGFloat h = floor(screen.size.height * 0.80);
    CGFloat w = floor(h * 0.75);
    CGFloat x = floor(screen.origin.x + (screen.size.width  - w) / 2.0);
    CGFloat y = floor(screen.origin.y + (screen.size.height - h) / 2.0);
    return NSMakeRect(x, y, w, h);
}

static NSTextField *
MakeLabel(NSString *text, NSRect frame)
{
    NSTextField *f = [[NSTextField alloc] initWithFrame:frame];
    [f setStringValue:text];
    [f setEditable:NO];
    [f setSelectable:NO];
    [f setBezeled:NO];
    [f setDrawsBackground:NO];
    [f setFont:[NSFont systemFontOfSize:12.0]];
    return f;
}

static NSButton *
MakeImageButton(NSString *imageName, NSRect frame, id target, SEL action)
{
    NSButton *btn = [[NSButton alloc] initWithFrame:frame];
    NSImage  *img = [NSImage imageNamed:imageName];
    [btn setImage:img];
    [btn setImagePosition:NSImageOnly];
    [btn setBordered:YES];
    [btn setBezelStyle:NSNeXTBezelStyle];
    [btn setButtonType:NSMomentaryPushInButton];
    [btn setTarget:target];
    [btn setAction:action];
    return btn;
}

/* ── Private method declarations ─────────────────────────────────── */

@interface WindowController ()
- (void)_buildUI;
- (void)_goToPage:(NSInteger)index;
- (void)_goToPagePushingHistory:(NSInteger)index;
- (void)_renderCurrentPage;
- (void)_updatePageLabel;
- (void)_selectZoomPopupForFactor:(CGFloat)factor;
- (void)_runSearchForQuery:(NSString *)query;
- (void)_applySearchResults;
- (void)_scrollViewDidScroll:(NSNotification *)note;
- (void)windowDidResize:(NSNotification *)notification;
- (void)_centerPageView;
- (void)showInfoPanel:(id)sender;
- (void)_applyZoomIndex:(NSInteger)idx;
- (NSInteger)_currentZoomIndex;
- (CGFloat)_fitWidthZoomFactor;
- (CGFloat)_fitPageZoomFactor;
- (void)_applyFitZoom;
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
    NSRect   frame = InitialWindowFrame();
    NSWindow *win  = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSTitledWindowMask
                           | NSClosableWindowMask
                           | NSMiniaturizableWindowMask
                           | NSResizableWindowMask
                  backing:NSBackingStoreBuffered
                    defer:NO];
    [win setMinSize:NSMakeSize(400.0, 300.0)];

    self = [super initWithWindow:win];   /* initWithWindow: retains it; release our alloc ref */
    if (self == nil) {
        return nil;
    }

    /* Restore saved window position and size — GNUstep saves to NSUserDefaults */
    [self setWindowFrameAutosaveName:@"PDFViewerMainWindow"];

    _currentPage       = 0;
    _zoomFactor        = kZoomLevels[kDefaultZoomIndex];
    _thumbnailsVisible = NO;
    _searchResults     = nil;
    _searchIndex       = -1;
    _viewMode          = (PDFViewMode)[[NSUserDefaults standardUserDefaults]
                             integerForKey:kViewModeKey];
    _navHistory        = [NSMutableArray array];
    _navHistoryIndex   = -1;
    _zoomMode          = PDFZoomModeFixed;

    [win setDelegate:(id)self];
    [self setDocument:document];
    [self _buildUI];

    /* Apply saved zoom preference */
    CGFloat savedZoom =
        [[NSUserDefaults standardUserDefaults]
             floatForKey:PDFViewerDefaultZoomKey];
    if (savedZoom > 0.0) {
        _zoomFactor = savedZoom;
        [self _selectZoomPopupForFactor:_zoomFactor];
    }

    return self;
}

- (void)_buildUI
{
    NSView  *content    = [[self window] contentView];
    NSRect   bounds     = [content bounds];
    CGFloat  fullWidth  = bounds.size.width;
    CGFloat  fullHeight = bounds.size.height;

    /* 1. Navigation bar ─────────────────────────────────────────────
     *
     * Controls are centred within the navbar.
     * Layout (left→right):
     *   [◀◀] [◀] [▶] [▶▶]  [page] of [total]  Zoom: [popup]  612×792 pt
     *
     * Total controls width is calculated first, then offset to centre.
     */
    NSRect navRect = NSMakeRect(0,
                                fullHeight - kNavbarHeight,
                                fullWidth, kNavbarHeight);
    NSView *navbar = [[NSView alloc] initWithFrame:navRect];
    [navbar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];

    /* Fixed control dimensions */
    static const CGFloat kBtnW   = 28.0;
    static const CGFloat kBtnH   = 24.0;
    static const CGFloat kGap    =  4.0;
    static const CGFloat kFieldW = 40.0;   /* page number field */
    static const CGFloat kFieldH = 24.0;
    static const CGFloat kTextH  = 18.0;   /* labels and "of" */
    static const CGFloat kPopupW = 70.0;
    static const CGFloat kPopupH = 24.0;

    /* Vertical centre of the navbar */
    CGFloat midY = kNavbarHeight / 2.0;
    #define VY(h) floor(midY - (h) / 2.0)

    /* Calculate total width for centering */
    CGFloat totalW = kBtnW*4 + kGap*3    /* 4 nav buttons */
                   + 8.0                 /* gap after buttons */
                   + kFieldW + 4.0       /* page field */
                   + 20.0 + 4.0          /* "of" label */
                   + 36.0 + 12.0         /* total label */
                   + 40.0 + 4.0          /* "Zoom:" label */
                   + kPopupW + 6.0       /* zoom popup */
                   + 28.0 + 4.0          /* infoPanel button + gap */
                   + kBtnW + kGap        /* singlePage button */
                   + kBtnW + kGap        /* continuous button */
                   + kBtnW;              /* find button */

    CGFloat bx = floor((fullWidth - totalW) / 2.0);
    if (bx < 4.0) bx = 4.0;

    /* Navigation buttons */
    NSButton *firstBtn = MakeImageButton(
        @"FirstPage",    NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(goToFirstPage:));
    bx += kBtnW + kGap;
    NSButton *prevBtn = MakeImageButton(
        @"PreviousPage", NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(goToPreviousPage:));
    bx += kBtnW + kGap;
    NSButton *nextBtn = MakeImageButton(
        @"NextPage",     NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(goToNextPage:));
    bx += kBtnW + kGap;
    NSButton *lastBtn = MakeImageButton(
        @"LastPage",     NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(goToLastPage:));
    bx += kBtnW + 8.0;

    /* Page number field — 40×24 px */
    _pageField = [[NSTextField alloc]
                    initWithFrame:NSMakeRect(bx, VY(kFieldH), kFieldW, kFieldH)];
    [_pageField setAlignment:NSCenterTextAlignment];
    [_pageField setFont:[NSFont systemFontOfSize:12.0]];
    [_pageField setTarget:self];
    [_pageField setAction:@selector(goToPageFromField:)];
    bx += kFieldW + 4.0;

    /* "of" — 20×20 px */
    NSTextField *ofLabel = MakeLabel(@"of", NSMakeRect(bx, VY(kTextH), 20.0, kTextH));
    bx += 20.0 + 4.0;

    /* total — 36×20 px */
    NSTextField *totalLabel = MakeLabel(@"—", NSMakeRect(bx, VY(kTextH), 36.0, kTextH));
    [totalLabel setTag:100];
    bx += 36.0 + 12.0;

    /* "Zoom:" — 40×20 px */
    NSTextField *zoomLabel = MakeLabel(@"Zoom:", NSMakeRect(bx, VY(kTextH), 40.0, kTextH));
    bx += 40.0 + 4.0;

    /* Zoom popup — 70 px wide, always pulls down */
    _zoomPopup = [[NSPopUpButton alloc]
                    initWithFrame:NSMakeRect(bx, VY(kPopupH), kPopupW, kPopupH)
                       pullsDown:NO];
    [[_zoomPopup cell] setArrowPosition:NSPopUpArrowAtBottom];
    [[_zoomPopup cell] setPreferredEdge:NSMaxYEdge];
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        [_zoomPopup addItemWithTitle:
            [NSString stringWithFormat:@"%.0f %%", kZoomLevels[i] * 100.0]];
    }
    /* Add separator then fit modes */
    [[_zoomPopup menu] addItem:[NSMenuItem separatorItem]];
    [_zoomPopup addItemWithTitle:@"Fit Width"];
    [[_zoomPopup lastItem] setTag:PDFZoomModeFitWidth];
    [_zoomPopup addItemWithTitle:@"Fit Page"];
    [[_zoomPopup lastItem] setTag:PDFZoomModeFitPage];

    [_zoomPopup selectItemAtIndex:kDefaultZoomIndex];
    [_zoomPopup setTarget:self];
    [_zoomPopup setAction:@selector(zoomChanged:)];
    bx += kPopupW + 6.0;

    /* Info Panel button — 28×24 px */
    NSButton *infoBtn = [[NSButton alloc]
                            initWithFrame:NSMakeRect(bx, VY(kBtnH), 28.0, kBtnH)];
    [infoBtn setImage:[NSImage imageNamed:@"infoPanel"]];
    [infoBtn setImagePosition:NSImageOnly];
    [infoBtn setBordered:YES];
    [infoBtn setBezelStyle:NSNeXTBezelStyle];
    [infoBtn setButtonType:NSMomentaryPushInButton];
    [infoBtn setTarget:self];
    [infoBtn setAction:@selector(showInfoPanel:)];
    bx += 28.0 + 4.0;

    /* Single Page button */
    NSButton *singleBtn = MakeImageButton(
        @"siglePage", NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(setSinglePageMode:));
    bx += kBtnW + kGap;

    /* Continuous button */
    NSButton *continuousBtn = MakeImageButton(
        @"continuousPage", NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(setContinuousMode:));
    bx += kBtnW + kGap;

    /* Find button */
    NSButton *findBtn = MakeImageButton(
        @"searchText", NSMakeRect(bx, VY(kBtnH), kBtnW, kBtnH),
        self, @selector(performFind:));

    #undef VY

    [navbar addSubview:firstBtn];
    [navbar addSubview:prevBtn];
    [navbar addSubview:nextBtn];
    [navbar addSubview:lastBtn];
    [navbar addSubview:_pageField];
    [navbar addSubview:ofLabel];
    [navbar addSubview:totalLabel];
    [navbar addSubview:zoomLabel];
    [navbar addSubview:_zoomPopup];
    [navbar addSubview:infoBtn];
    [navbar addSubview:singleBtn];
    [navbar addSubview:continuousBtn];
    [navbar addSubview:findBtn];
    [content addSubview:navbar];

    /* 2. Separator */
    NSRect sepRect = NSMakeRect(0,
                                fullHeight - kNavbarHeight - kSeparatorHeight,
                                fullWidth, kSeparatorHeight);
    NSBox *separator = [[NSBox alloc] initWithFrame:sepRect];
    [separator setBoxType:NSBoxSeparator];
    [separator setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [content addSubview:separator];

    /* 4. Body — sidebar + scroll view side by side (no NSSplitView) */
    CGFloat bodyTop    = fullHeight - kNavbarHeight - kSeparatorHeight;
    CGFloat bodyHeight = bodyTop;

    /* 4a. Thumbnail sidebar — starts hidden, zero width */
    _thumbnailView = [[ThumbnailView alloc]
                        initWithFrame:NSMakeRect(0, 0, kSidebarWidth, bodyHeight)];
    [_thumbnailView setDelegate:(id)self];
    [_thumbnailView setAutoresizingMask:NSViewHeightSizable];
    [_thumbnailView setHidden:YES];
    [content addSubview:_thumbnailView];

    /* 4b. Scroll view — starts full width */
    _scrollView = [[NSScrollView alloc]
                    initWithFrame:NSMakeRect(0, 0, fullWidth, bodyHeight)];
    [_scrollView setHasVerticalScroller:YES];
    [_scrollView setHasHorizontalScroller:YES];
    [_scrollView setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [_scrollView setDrawsBackground:YES];
    [_scrollView setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];

    /* Replace the default NSClipView with CenteredClipView so the page
     * is always centred when smaller than the visible area */
    CenteredClipView *clipView =
        [[CenteredClipView alloc] initWithFrame:[[_scrollView contentView] frame]];
    [clipView setBackgroundColor:[NSColor colorWithDeviceWhite:0.55 alpha:1.0]];
    [_scrollView setContentView:clipView];

    _pageContainer = [[GrayContainerView alloc]
                         initWithFrame:NSMakeRect(0, 0, fullWidth, bodyHeight)];
    [_pageContainer setAutoresizingMask:NSViewNotSizable];

    _pageView = [[PDFPageView alloc]
                    initWithFrame:NSMakeRect(0, 0, fullWidth, bodyHeight)];
    [_pageView setDelegate:(id)self];
    [_pageContainer addSubview:_pageView];

    _continuousView = [[PDFContinuousView alloc]
                          initWithFrame:NSMakeRect(0, 0, fullWidth, bodyHeight)];

    /* Set initial document view based on saved mode */
    if (_viewMode == PDFViewModeContinuous) {
        [_scrollView setDocumentView:_continuousView];
    } else {
        [_scrollView setDocumentView:_pageContainer];
    }

    /* Track scroll to sync _currentPage in continuous mode */
    [[_scrollView contentView] setPostsBoundsChangedNotifications:YES];
    [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(_scrollViewDidScroll:)
                   name:NSViewBoundsDidChangeNotification
                 object:[_scrollView contentView]];

    [content addSubview:_scrollView];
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
    _currentPage = 0;
    _pdfDocument = [(PDFViewerDocument *)[self document] pdfDocument];

    [[PDFPageCache sharedCache] invalidateAll];

    if (_viewMode == PDFViewModeContinuous) {
        [_continuousView loadDocument:_pdfDocument zoomFactor:_zoomFactor];
        [_continuousView scrollToPageIndex:0];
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
        _zoomMode   = PDFZoomModeFixed;
        _zoomFactor = kZoomLevels[idx];
        [[PDFPageCache sharedCache] invalidateAll];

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

    _zoomMode   = PDFZoomModeFixed;
    _zoomFactor = kZoomLevels[idx];
    [_zoomPopup selectItemAtIndex:idx];

    [[PDFPageCache sharedCache] invalidateAll];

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
    /* Find the index matching the current zoom factor.
     * Do NOT use indexOfSelectedItem — GNUstep may not update it
     * immediately after selectItemAtIndex:. */
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        if (fabs(kZoomLevels[i] - _zoomFactor) < 0.001) {
            return i;
        }
    }
    return kDefaultZoomIndex;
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
    [[NSUserDefaults standardUserDefaults] setInteger:_viewMode
                                               forKey:kViewModeKey];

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
    [[NSUserDefaults standardUserDefaults] setInteger:_viewMode
                                               forKey:kViewModeKey];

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
    _thumbnailsVisible = !_thumbnailsVisible;

    NSView  *content    = [[self window] contentView];
    NSRect   bounds     = [content bounds];
    CGFloat  fullWidth  = MAX(bounds.size.width,  0.0);
    CGFloat  bodyTop    = bounds.size.height - kNavbarHeight - kSeparatorHeight;
    CGFloat  bodyHeight = MAX(bodyTop, 0.0);

    if (_thumbnailsVisible) {
        CGFloat sideWidth   = MIN(kSidebarWidth, fullWidth);
        CGFloat scrollWidth = MAX(fullWidth - sideWidth, 0.0);

        [_thumbnailView setHidden:NO];
        [_thumbnailView setFrame:NSMakeRect(0,         0,
                                            sideWidth, bodyHeight)];
        [_scrollView    setFrame:NSMakeRect(sideWidth, 0,
                                            scrollWidth, bodyHeight)];
        [_thumbnailView reloadWithDocument:_pdfDocument];
        [_thumbnailView selectPageAtIndex:_currentPage];
    } else {
        [_thumbnailView setHidden:YES];
        [_scrollView    setFrame:NSMakeRect(0, 0, fullWidth, bodyHeight)];
    }

    /* Re-centre after the scroll view frame changes */
    if (_viewMode == PDFViewModeSinglePage) {
        [self _centerPageView];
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

- (void)windowDidResize:(NSNotification *)notification
{
    if (_viewMode == PDFViewModeSinglePage) {
        [self _centerPageView];
    }
    /* Recalculate if in a fit mode */
    [self _applyFitZoom];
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
    NSSize  clipSize  = [[_scrollView contentView] bounds].size;

    /* Container fills the visible area or the page — whichever is larger */
    CGFloat contW = MAX(imageSize.width,  clipSize.width);
    CGFloat contH = MAX(imageSize.height, clipSize.height);

    /* Centre the page inside the container */
    CGFloat pageX = floor((contW - imageSize.width)  / 2.0);
    CGFloat pageY = floor((contH - imageSize.height) / 2.0);

    [_pageContainer setFrameSize:NSMakeSize(contW, contH)];
    [_pageView      setFrame:NSMakeRect(pageX, pageY,
                                        imageSize.width, imageSize.height)];

    /* Force a full redraw of the container to eliminate ghost trails
     * left by previous zoom levels. The container background (gray)
     * must be repainted before the page view redraws at the new size. */
    [_pageContainer setNeedsDisplay:YES];
    [_pageContainer displayIfNeeded];
}

- (void)_updatePageLabel
{
    PDFDocument *doc   = _pdfDocument;
    NSInteger    total = (doc != nil) ? [doc pageCount] : 0;

    if (_pageField != nil) {
        [_pageField setStringValue:
            [NSString stringWithFormat:@"%ld", (long)(_currentPage + 1)]];
    }

    NSTextField *totalLabel =
        (NSTextField *)[[[self window] contentView] viewWithTag:100];
    if (totalLabel != nil) {
        [totalLabel setStringValue:
            [NSString stringWithFormat:@"%ld", (long)total]];
    }
}


- (void)_selectZoomPopupForFactor:(CGFloat)factor
{
    for (NSInteger i = 0; i < kZoomLevelCount; i++) {
        if (fabs(kZoomLevels[i] - factor) < 0.001) {
            [_zoomPopup selectItemAtIndex:i];
            return;
        }
    }
    [_zoomPopup selectItemAtIndex:kDefaultZoomIndex];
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

@end
