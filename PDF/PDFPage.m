/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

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
@synthesize documentKey = _documentKey;

/* ── Designated initialiser (package-private) ── */

- (instancetype)initWithPopplerPage:(PopplerPage *)page index:(NSInteger)index
{
    NSParameterAssert(page != NULL);

    self = [super init];
    if (self == nil) {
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
    poppler_page_render(page, cr);   /* for the screen: with all the annotations */

    cairo_destroy(cr);
    cairo_surface_flush(surface);

    /* ── 4. Copy the pixels to an NSBitmapImageRep, which owns its memory ──
     *
     * Cairo keeps each pixel in a 32-bit word (alpha, red, green and blue from
     * the highest byte) and the rep wants the bytes in the order R G B A.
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
    unsigned char       *dst    = [rep bitmapData];
    const unsigned char *src    = cairo_image_surface_get_data(surface);
    int                  stride = cairo_image_surface_get_stride(surface);

    if (dst == NULL || src == NULL) {
        cairo_surface_destroy(surface);
        return nil;
    }

    for (int y = 0; y < imgH; y++) {
        const uint32_t *pixel = (const uint32_t *)(const void *)(src + (size_t)y * stride);

        for (int x = 0; x < imgW; x++, pixel++, dst += 4) {
            dst[0] = (unsigned char)(*pixel >> 16);
            dst[1] = (unsigned char)(*pixel >> 8);
            dst[2] = (unsigned char)(*pixel);
            dst[3] = (unsigned char)(*pixel >> 24);
        }
    }
    cairo_surface_destroy(surface);

    NSImage *image =
        [[NSImage alloc] initWithSize:NSMakeSize((CGFloat)imgW, (CGFloat)imgH)];
    [image addRepresentation:rep];
    /* Otherwise GNUstep keeps a second copy of the page when it is drawn, which
     * the limit of PDFPageCache does not count. */
    [image setCacheMode:NSImageCacheNever];

    return image;
}

/* ── Text search ── */

/**
 * Coordinate conversion helpers.
 *
 * The search of Poppler uses PDF coordinates: origin at bottom-left, Y grows
 * upward (its text selection does not: see PopplerSelectionFromViewRect).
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
 * Convert a view-coordinate NSRect to the rectangle of a text selection, in
 * points. Unlike the search, poppler_page_get_text_layout() counts Y from the
 * top of the page, as the view does, so there is nothing to flip.
 */
static PopplerRectangle
PopplerSelectionFromViewRect(NSRect r, double scale)
{
    PopplerRectangle pr;
    pr.x1 = NSMinX(r) / scale;
    pr.x2 = NSMaxX(r) / scale;
    pr.y1 = NSMinY(r) / scale;
    pr.y2 = NSMaxY(r) / scale;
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

/* ── Text selection ── */

/** YES when the character box @a c is under the selection @a s (both in points,
 *  counted from the top left): its middle is within the sides, and at least half
 *  of it, or of a selection lower than a line, is covered from top to bottom. */
static BOOL
SelectionCoversChar(PopplerRectangle s, PopplerRectangle c)
{
    double middle  = (c.x1 + c.x2) / 2.0;
    double covered = MIN(s.y2, c.y2) - MAX(s.y1, c.y1);
    double height  = MIN(s.y2 - s.y1, c.y2 - c.y1);

    return middle >= s.x1 && middle <= s.x2 &&
           covered > 0.0 && covered >= height / 2.0;
}

/* The words under the rectangle, and no others. The selection functions of
 * Poppler are not used because they take the rectangle as the two ends of a
 * run of text: they add the lines in between, and the nearest one when there
 * is nothing under it. */
- (NSString *)textInRect:(NSRect)selectionRect zoomFactor:(CGFloat)zoomFactor
{
    if (NSIsEmptyRect(selectionRect) || zoomFactor <= 0.0) {
        return nil;
    }

    PopplerPage      *page = (PopplerPage *)_popplerPage;
    PopplerRectangle  sel  =
        PopplerSelectionFromViewRect(selectionRect, (double)zoomFactor);

    gchar            *text  = poppler_page_get_text(page);
    PopplerRectangle *boxes = NULL;
    guint             count = 0;

    if (text == NULL ||
        !poppler_page_get_text_layout(page, &boxes, &count)) {
        g_free(text);
        return nil;
    }

    GString     *result  = g_string_new(NULL);
    const gchar *p       = text;
    guint        i       = 0;       /* boxes[i] is the box of the character at p */
    BOOL         newLine = NO;      /* a line ended since the last word taken */

    while (*p != '\0' && i < count) {
        gunichar c = g_utf8_get_char(p);
        if (g_unichar_isspace(c)) {
            if (c == '\n') newLine = YES;
            p = g_utf8_next_char(p);
            i++;
            continue;
        }

        /* A word goes up to the next space; the characters of the languages
         * that do not separate words (g_unichar_iswide) go one by one. */
        const gchar *word    = p;
        BOOL         wide    = g_unichar_iswide(c);
        BOOL         covered = NO;
        do {
            if (SelectionCoversChar(sel, boxes[i])) covered = YES;
            p = g_utf8_next_char(p);
            i++;
            c = g_utf8_get_char(p);
        } while (!wide && *p != '\0' && i < count &&
                 !g_unichar_isspace(c) && !g_unichar_iswide(c));

        if (!covered) continue;
        if (result->len > 0) {
            BOOL together = (word > text &&
                             !g_unichar_isspace(g_utf8_get_char(g_utf8_prev_char(word))));
            if (newLine)        g_string_append_c(result, '\n');
            else if (!together) g_string_append_c(result, ' ');
        }
        g_string_append_len(result, word, p - word);
        newLine = NO;
    }

    NSString *string = (result->len > 0)
                     ? [NSString stringWithUTF8String:result->str] : nil;
    g_string_free(result, TRUE);
    g_free(boxes);
    g_free(text);
    return string;
}

@end
