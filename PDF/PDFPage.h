/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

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
 * Thread safety: -renderAtWidth: may be called from any thread.
 * All other methods must be called from the main thread.
 */
@interface PDFPage : NSObject
{
@private
    void      *_popplerPage;   /* PopplerPage* — opaque to callers */
    NSInteger  _index;
    NSSize     _pointSize;     /* Page size in PDF points (1 pt = 1/72 in) */
}

/** Zero-based index of this page inside its document. */
@property (nonatomic, readonly) NSInteger index;

/** Page dimensions in PDF points. */
@property (nonatomic, readonly) NSSize pointSize;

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
 * Extracts the plain text contained within @a selectionRect.
 * @a selectionRect must be in flipped view coordinates (pixels)
 * at the given @a zoomFactor.
 *
 * Returns nil if no text is found in the rectangle.
 */
- (NSString *)textInRect:(NSRect)selectionRect zoomFactor:(CGFloat)zoomFactor;

@end
