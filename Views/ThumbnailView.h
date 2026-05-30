/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

@class PDFDocument;

/**
 * ThumbnailView
 *
 * Displays a vertical strip of small page thumbnails.
 * Uses a table view (single column, no header) so GNUstep
 * can recycle cells efficiently even for large documents.
 *
 * Delegate: notifies WindowController when a thumbnail is clicked.
 */
@protocol ThumbnailViewDelegate <NSObject>
- (void)thumbnailView:(id)thumbnailView didSelectPageAtIndex:(NSInteger)index;
@end

@interface ThumbnailView : NSView <NSTableViewDataSource, NSTableViewDelegate>
{
@private
    NSScrollView        *_scrollView;
    NSTableView         *_tableView;
    PDFDocument         *_document;
    NSInteger            _selectedIndex;
}

@property (nonatomic, weak) id<ThumbnailViewDelegate> delegate;

/** Loads thumbnails for a new document; resets selection to page 0. */
- (void)reloadWithDocument:(PDFDocument *)document;

/** Programmatically selects a row without triggering the delegate. */
- (void)selectPageAtIndex:(NSInteger)index;

@end
