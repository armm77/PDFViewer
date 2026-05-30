/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPage.h"
#import <AppKit/AppKit.h>

#include <poppler/glib/poppler.h>
#include <cairo/cairo.h>

/* ── Private initialiser declared here so PDFDocument can use it ── */
@interface PDFPage (Private)
- (instancetype)initWithPopplerPage:(PopplerPage *)page index:(NSInteger)index;
@end

@implementation PDFPage

@synthesize index     = _index;
@synthesize pointSize = _pointSize;

/* ── Designated initialiser (package-private) ── */

- (instancetype)initWithPopplerPage:(PopplerPage *)page index:(NSInteger)index
{
    NSParameterAssert(page != NULL);

    self = [super init];
    if (self == nil) {
        return nil;
    }

    if (page == NULL) {
        return nil;
    }
    _popplerPage = (void *)g_object_ref(page);
    _index       = index;

    double w, h;
    poppler_page_get_size((PopplerPage *)_popplerPage, &w, &h);
    _pointSize = NSMakeSize((CGFloat)w, (CGFloat)h);

    return self;
}

- (void)dealloc
{
    /* ARC does not manage C pointers — must free GLib ref manually. */
    if (_popplerPage != NULL) {
        g_object_unref((PopplerPage *)_popplerPage);
        _popplerPage = NULL;
    }
}

/* ── Rendering ── */

- (NSImage *)renderAtWidth:(CGFloat)targetWidth
{
    if (targetWidth <= 0.0 || _pointSize.width <= 0.0) {
        return nil;
    }

    if (_popplerPage == NULL) return nil;
    PopplerPage *page  = (PopplerPage *)_popplerPage;
    double       scale = (double)targetWidth / (double)_pointSize.width;
    int          imgW  = (int)ceil((double)_pointSize.width  * scale);
    int          imgH  = (int)ceil((double)_pointSize.height * scale);


    if (imgW <= 0 || imgH <= 0) {
        return nil;
    }

    /* ── 1. Allocate Cairo ARGB32 surface ── */
    cairo_surface_t *surface =
        cairo_image_surface_create(CAIRO_FORMAT_ARGB32, imgW, imgH);

    if (cairo_surface_status(surface) != CAIRO_STATUS_SUCCESS) {
        cairo_surface_destroy(surface);
        return nil;
    }

    cairo_t *cr = cairo_create(surface);

    if (cairo_status(cr) != CAIRO_STATUS_SUCCESS) {
        cairo_destroy(cr);
        cairo_surface_destroy(surface);
        return nil;
    }

    /* ── 2. White background ── */
    cairo_set_source_rgb(cr, 1.0, 1.0, 1.0);
    cairo_paint(cr);

    /* ── 3. Scale, flip coordinates and render PDF page ──
     *
     * PDF coordinate system: origin at bottom-left, Y grows upward.
     * Cairo coordinate system: origin at top-left, Y grows downward.
     *
     * To correct the vertical flip we must:
     *   1. Translate the origin to the bottom of the image.
     *   2. Scale Y by -1 to flip vertically.
     *   3. Then apply the zoom scale.
     */
    cairo_translate(cr, 0, imgH);
    cairo_scale(cr, scale, -scale);
    poppler_page_render_for_printing(page, cr);

    cairo_destroy(cr);
    cairo_surface_flush(surface);

    /* ── 4. Bridge Cairo BGRA → NSBitmapImageRep RGBA ──
     *
     * Cairo ARGB32 stores pixels as 32-bit words in native endianness:
     *   on little-endian:  byte order in memory is B G R A
     * NSBitmapImageRep with NSDeviceRGBColorSpace expects: R G B A
     * We must swap R and B channels per pixel.
     */
    unsigned char *src    = cairo_image_surface_get_data(surface);
    int            stride = cairo_image_surface_get_stride(surface);
    NSInteger      bytes  = (NSInteger)imgW * (NSInteger)imgH * 4;

    unsigned char *buf = (unsigned char *)malloc((size_t)bytes);
    if (buf == NULL) {
        cairo_surface_destroy(surface);
        return nil;
    }

    for (int y = 0; y < imgH; y++) {
        const unsigned char *srcRow = src + y * stride;
        unsigned char       *dstRow = buf + y * imgW * 4;

        for (int x = 0; x < imgW; x++) {
            dstRow[0] = srcRow[2]; /* R ← Cairo B */
            dstRow[1] = srcRow[1]; /* G */
            dstRow[2] = srcRow[0]; /* B ← Cairo R */
            dstRow[3] = srcRow[3]; /* A */
            srcRow += 4;
            dstRow += 4;
        }
    }

    cairo_surface_destroy(surface);

    /*
     * ── 5. Wrap in NSBitmapImageRep ──
     *
     * Pass planes=NULL so NSBitmapImageRep allocates and owns its
     * own pixel buffer. We then copy our RGBA data into it.
     * This avoids the use-after-free that occurs when passing a
     * malloc'd buffer and then calling free(buf) — GNUstep's
     * NSBitmapImageRep does NOT copy the data when planes != NULL.
     */
    NSBitmapImageRep *rep =
        [[NSBitmapImageRep alloc]
                initWithBitmapDataPlanes:NULL
                              pixelsWide:(NSInteger)imgW
                              pixelsHigh:(NSInteger)imgH
                           bitsPerSample:8
                         samplesPerPixel:4
                                hasAlpha:YES
                                isPlanar:NO
                          colorSpaceName:NSDeviceRGBColorSpace
                             bytesPerRow:(NSInteger)(imgW * 4)
                            bitsPerPixel:32];

    if (rep == nil) {
        free(buf);
        return nil;
    }

    /* Copy RGBA pixels into the rep's own buffer */
    unsigned char *repData = [rep bitmapData];
    memcpy(repData, buf, (size_t)(imgW * imgH * 4));
    free(buf);

    NSImage *image =
        [[NSImage alloc] initWithSize:NSMakeSize((CGFloat)imgW, (CGFloat)imgH)];
    [image addRepresentation:rep];

    return image;
}

/* ── Text search ── */

/**
 * Coordinate conversion helpers.
 *
 * Poppler uses PDF coordinates: origin at bottom-left, Y grows upward.
 * PDFPageView uses flipped coordinates: origin at top-left, Y grows downward.
 *
 * To convert a Poppler PopplerRectangle (PDF pts) → NSRect (view pixels):
 *   1. Scale x/y/w/h from points to pixels using zoomFactor.
 *   2. Flip Y: viewY = pageHeightPx - popplerRect.y2 * scale
 *              (y2 is the TOP edge in PDF coords after flipping)
 */
static NSRect
ViewRectFromPopplerRect(PopplerRectangle r, double scale, double pageHeightPx)
{
    CGFloat x = (CGFloat)(r.x1 * scale);
    CGFloat y = (CGFloat)(pageHeightPx - r.y2 * scale);   /* flip Y */
    CGFloat w = (CGFloat)((r.x2 - r.x1) * scale);
    CGFloat h = (CGFloat)((r.y2 - r.y1) * scale);
    return NSMakeRect(x, y, w, h);
}

/**
 * Convert a view-coordinate NSRect back to a PopplerRectangle in PDF points.
 */
static PopplerRectangle
PopplerRectFromViewRect(NSRect r, double scale, double pageHeightPx)
{
    PopplerRectangle pr;
    pr.x1 = r.origin.x / scale;
    pr.x2 = (r.origin.x + r.size.width) / scale;
    /* Flip Y back: PDF y1 (bottom) and y2 (top) */
    pr.y2 = (pageHeightPx - r.origin.y) / scale;
    pr.y1 = pr.y2 - r.size.height / scale;
    return pr;
}

- (NSArray *)findText:(NSString *)text zoomFactor:(CGFloat)zoomFactor
{
    if ([text length] == 0 || _pointSize.width <= 0.0) {
        return [NSArray array];
    }

    PopplerPage *page  = (PopplerPage *)_popplerPage;
    double       scale = (double)zoomFactor;
    double       pageH = (double)_pointSize.height * scale;

    /* poppler_page_find_text returns a GList of PopplerRectangle*. */
    GList *matches =
        poppler_page_find_text(page, [text UTF8String]);

    NSMutableArray *result =
        [NSMutableArray arrayWithCapacity:g_list_length(matches)];

    for (GList *item = matches; item != NULL; item = item->next) {
        PopplerRectangle *pr = (PopplerRectangle *)item->data;
        NSRect viewRect = ViewRectFromPopplerRect(*pr, scale, pageH);
        [result addObject:[NSValue valueWithRect:viewRect]];
        poppler_rectangle_free(pr);
    }

    g_list_free(matches);

    return result;
}

- (NSString *)textInRect:(NSRect)selectionRect zoomFactor:(CGFloat)zoomFactor
{
    if (_pointSize.width <= 0.0) {
        return nil;
    }

    PopplerPage *page  = (PopplerPage *)_popplerPage;
    double       scale = (double)zoomFactor;
    double       pageH = (double)_pointSize.height * scale;

    PopplerRectangle pr =
        PopplerRectFromViewRect(selectionRect, scale, pageH);

    /* Clamp to page bounds */
    pr.x1 = MAX(0.0, pr.x1);
    pr.y1 = MAX(0.0, pr.y1);
    pr.x2 = MIN((double)_pointSize.width,  pr.x2);
    pr.y2 = MIN((double)_pointSize.height, pr.y2);

    if (pr.x2 <= pr.x1 || pr.y2 <= pr.y1) {
        return nil;
    }

    gchar *text = poppler_page_get_selected_text(
                      page,
                      POPPLER_SELECTION_WORD,
                      &pr);

    if (text == NULL) {
        return nil;
    }

    NSString *result = [NSString stringWithUTF8String:text];
    g_free(text);

    return result;
}

@end
