/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>
#import "../Views/PDFPageView.h"
#import "../Views/PDFViewerZoom.h"

@class PDFViewerDocument;
@class PDFDocument;
@class PDFPageView;
@class DocumentScrollView;
@class PDFContinuousView;
@class ThumbnailView;

typedef NS_ENUM(NSInteger, PDFViewMode) {
    PDFViewModeSinglePage  = 0,
    PDFViewModeContinuous  = 1,
};

@interface WindowController : NSWindowController
{
@private
    IBOutlet NSBox             *_navbar;
    IBOutlet NSBox             *_documentContainer;
    IBOutlet NSBox             *_thumbnailContainer;
    DocumentScrollView         *_scrollView;
    NSBox                      *_separatorLine;        /* divider below navbar */
    NSView                     *_pageContainer;
    PDFPageView                *_pageView;
    PDFContinuousView          *_continuousView;
    ThumbnailView              *_thumbnailView;
    IBOutlet NSTextField       *_pageField;
    IBOutlet NSPopUpButton     *_zoomPopup;
    IBOutlet NSButton          *_totalLabel;   /* "of N" — NSButton in GORM */

    PDFDocument        *_pdfDocument;     /* direct reference — avoids [self document] */
    NSInteger   _currentPage;
    CGFloat     _zoomFactor;
    BOOL        _thumbnailsVisible;
    PDFViewMode _viewMode;
    BOOL        _moved;            /* moved from where it was opened... */
    NSPoint     _openedOrigin;     /* ... which is here */
    NSArray    *_nibObjects;       /* top level objects of Document.gorm */
    BOOL        _movingDocument;   /* the scrolling is not the user's */

    /* Thumbnail sidebar show/hide animation. The window is resized only ONCE
     * (it never animates), and the document stays anchored to the right at a
     * fixed width; only the thumbnail panel slides in/out from the left, so
     * just the panel's strip is redrawn each frame — no flicker. */
    BOOL            _thumbnailAnimating;
    CGFloat         _sidebarShift;         /* what showing it moved the window... */
    CGFloat         _sidebarGrowth;        /* ... and widened it */
    CGFloat         _thumbSlideProgress;   /* 0 = panel hidden (left), 1 = fully shown */
    NSTimer        *_thumbAnimTimer;
    NSTimeInterval  _animStartTime;
    BOOL            _animShowing;

    NSArray    *_searchResults;
    NSInteger   _searchIndex;
    NSString   *_searchQuery;      /* the text that gave _searchResults */

    /* Navigation history */
    NSMutableArray *_navHistory;   /* NSNumber(NSInteger) page indices */
    NSInteger       _navHistoryIndex;

    /* Zoom mode */
    PDFZoomMode _zoomMode;
    NSInteger   _zoomLevelIndex;   /* logical kZoomLevels index when in Fixed mode */

    /* Initial open state (restore last page / first-time view mode) */
    NSInteger   _pendingInitialPage;
    BOOL        _didInitialLoad;
}

- (instancetype)initForDocument:(PDFViewerDocument *)document;
- (void)reloadDocument;
- (NSInteger)currentPageIndex;

/* ── Document menu ── */
- (IBAction)goToFirstPage:(id)sender;
- (IBAction)goToPreviousPage:(id)sender;
- (IBAction)goToNextPage:(id)sender;
- (IBAction)goToLastPage:(id)sender;
- (IBAction)goToPageFromField:(id)sender;
- (IBAction)zoomChanged:(id)sender;
- (IBAction)zoomIn:(id)sender;
- (IBAction)zoomOut:(id)sender;
- (IBAction)zoomReset:(id)sender;
- (IBAction)zoomFitWidth:(id)sender;
- (IBAction)zoomFitPage:(id)sender;

/* ── Navigation history ── */
- (IBAction)goBack:(id)sender;
- (IBAction)goForward:(id)sender;

/* ── Edit menu ── */
- (IBAction)performFind:(id)sender;
- (IBAction)findNext:(id)sender;
- (IBAction)findPrevious:(id)sender;
- (IBAction)clearSearch:(id)sender;
- (IBAction)copy:(id)sender;
- (IBAction)performFindPanelAction:(id)sender;
- (IBAction)centerSelectionInVisibleArea:(id)sender;

/* ── Display menu ── */
- (IBAction)showInfoPanel:(id)sender;
- (IBAction)toggleThumbnails:(id)sender;
- (IBAction)setSinglePageMode:(id)sender;
- (IBAction)setContinuousMode:(id)sender;

@end
