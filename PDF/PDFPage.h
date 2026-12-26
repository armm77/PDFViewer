/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <Foundation/Foundation.h>

/**
 * PDFPage
 *
 * Wraps a single PopplerPage and provides:
 *  - Rendering to NSImage via Cairo.
 *  - Text search returning highlight rectangles in view coordinates.
 *  - Text extraction for a selection rectangle in view coordinates.
 *
 * All rectangles passed to and returned from this class use the
 * flipped coordinate system of PDFPageView (Y=0 at top, in pixels).
 *
 * All methods must be called from the main thread: Poppler does not let several
 * threads use the same document.
 */
@interface PDFPage : NSObject
{
@private
    void      *_popplerPage;   /* PopplerPage* — opaque to callers */
    NSInteger  _index;
    NSSize     _pointSize;     /* Page size in PDF points (1 pt = 1/72 in) */
    NSString  *_documentKey;   /* Owning document's file path (for cache scoping) */
}

@property (nonatomic, readonly) NSInteger index;
@property (nonatomic, readonly) NSSize pointSize;

/**
 * Identifier of the owning document (its file path), set by PDFDocument
 * when the page is vended. Used to scope cache keys so that pages from
 * different documents never collide. May be nil for unowned pages.
 */
@property (nonatomic, copy) NSString *documentKey;

/**
 * Renders the page to an NSImage scaled so that the page width
 * matches @a targetWidth in pixels.
 *
 * Returns nil on failure.
 */
- (NSImage *)renderAtWidth:(CGFloat)targetWidth;

/**
 * Searches for @a text in the page and returns an NSArray of NSValue
 * objects, each wrapping an NSRect in flipped view coordinates
 * (pixels) at the given @a zoomFactor.
 *
 * Returns an empty array when no matches are found.
 * The search is case-insensitive.
 */
- (NSArray *)findText:(NSString *)text zoomFactor:(CGFloat)zoomFactor;

/**
 * Returns the words under @a selectionRect (flipped view coordinates, pixels,
 * at the given @a zoomFactor), or nil when there are none.
 */
- (NSString *)textInRect:(NSRect)selectionRect zoomFactor:(CGFloat)zoomFactor;

@end
