/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFPageCache.h"
#import "PDFPage.h"
#import <AppKit/AppKit.h>   /* NSImage, NSSize */

/* ── Default and limits ──────────────────────────────────────────── */

/** Default maximum cache size: 128 MB expressed in bytes. */
static const NSInteger kPDFPageCacheDefaultMaxCostBytes = 128 * 1024 * 1024;

/** Absolute maximum the user may configure: 1 GB. */
static const NSInteger kPDFPageCacheAbsoluteMaxCostBytes = 1024 * 1024 * 1024;

/** NSUserDefaults key for the user-configured limit. */
NSString * const PDFPageCacheMaxCostDefaultsKey = @"PDFPageCacheMaxCostBytes";
NSString * const PDFViewerScaleModeKey          = @"PDFViewerScaleMode";
NSString * const PDFViewerRestoreLastPageKey    = @"PDFViewerRestoreLastPage";
NSString * const PDFViewerFirstTimeViewModeKey  = @"PDFViewerFirstTimeViewMode";

NSString * const PDFViewerPreferencesDidChangeNotification =
    @"PDFViewerPreferencesDidChangeNotification";

/** Fallback screen resolution (dots per inch) used when the windowing
 *  system does not report a meaningful NSDeviceResolution. 96 DPI is the
 *  conventional assumption for desktop displays. */
static const CGFloat kFallbackScreenPPI = 96.0;

/** Reads the main screen's horizontal resolution in dots per inch. */
static CGFloat PDFViewerScreenPPI(void)
{
    NSScreen *screen = [NSScreen mainScreen];
    if (screen != nil) {
        NSValue *resVal = [[screen deviceDescription] objectForKey:NSDeviceResolution];
        if (resVal != nil) {
            NSSize res = [resVal sizeValue];   /* dots per inch */
            /* GNUstep frequently reports the logical 72 dpi; in that case
             * print-size mode collapses to 1:1, which is the safe behaviour. */
            if (res.width > 1.0) {
                return res.width;
            }
        }
    }
    return kFallbackScreenPPI;
}

CGFloat PDFViewerScaleCalibration(void)
{
    NSInteger mode = [[NSUserDefaults standardUserDefaults]
                         integerForKey:PDFViewerScaleModeKey];
    if (mode == PDFViewerScaleModePrintSize) {
        CGFloat factor = PDFViewerScreenPPI() / 72.0;
        return (factor > 0.0) ? factor : 1.0;
    }
    return 1.0;
}

/* ── Cache key helper ────────────────────────────────────────────── */

/**
 * Returns a string key that uniquely identifies a rendered image.
 * Format: "<documentKey>|<pageIndex>|<width>"
 *
 * The document key (the owning document's file path, set by PDFDocument)
 * scopes entries per document, so pages with the same index and width in
 * two different documents never collide.
 */
static inline NSString *
CacheKeyForPage(PDFPage *page, CGFloat width)
{
    NSString *docKey = [page documentKey];
    if (docKey == nil) {
        docKey = @"";
    }
    return [NSString stringWithFormat:@"%@|%ld|%.4f",
            docKey, (long)[page index], width];
}

/** Bytes that the bitmap of an image takes. */
static inline NSInteger
CostOfImage(NSImage *image)
{
    NSSize size = [image size];
    return (NSInteger)(size.width * size.height * 4.0);
}

/* ── Implementation ──────────────────────────────────────────────── */

@interface PDFPageCache ()
- (void)_removeImageForKey:(NSString *)key;
- (void)_dropOldImages;
@end

@implementation PDFPageCache

+ (instancetype)sharedCache
{
    static PDFPageCache      *instance;
    static dispatch_once_t    onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[PDFPageCache alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self == nil) {
        return nil;
    }

    _images = [[NSMutableDictionary alloc] init];
    _keys   = [[NSMutableArray alloc] init];
    [self reloadCostLimitFromDefaults];

    return self;
}

/* ── Public API ── */

- (NSImage *)imageForPage:(PDFPage *)page width:(CGFloat)width
{
    NSParameterAssert(page != nil);
    NSString *key   = CacheKeyForPage(page, width);
    NSImage  *image = [_images objectForKey:key];
    if (image != nil) {
        [_keys removeObject:key];
        [_keys addObject:key];
        return image;
    }

    image = [page renderAtWidth:width];
    if (image != nil) {
        [_images setObject:image forKey:key];
        [_keys addObject:key];
        _cost += CostOfImage(image);
        [self _dropOldImages];
    }
    return image;
}

- (void)_removeImageForKey:(NSString *)key
{
    NSImage *image = [_images objectForKey:key];
    if (image == nil) return;

    _cost -= CostOfImage(image);
    [_images removeObjectForKey:key];
    [_keys removeObject:key];
}

/** Drops the images used longest ago until the rest are within the limit. */
- (void)_dropOldImages
{
    while (_cost > _costLimit && [_keys count] > 1) {
        [self _removeImageForKey:[_keys objectAtIndex:0]];
    }
}

- (void)invalidateEntriesForDocumentPath:(NSString *)path
{
    NSParameterAssert(path != nil);
    NSString *prefix = [path stringByAppendingString:@"|"];
    for (NSString *key in [_keys copy]) {
        if ([key hasPrefix:prefix]) [self _removeImageForKey:key];
    }
}

- (void)reloadCostLimitFromDefaults
{
    NSInteger limit =
        [[NSUserDefaults standardUserDefaults]
                integerForKey:PDFPageCacheMaxCostDefaultsKey];

    if (limit <= 0) {
        limit = kPDFPageCacheDefaultMaxCostBytes;
    } else if (limit > kPDFPageCacheAbsoluteMaxCostBytes) {
        limit = kPDFPageCacheAbsoluteMaxCostBytes;
    }

    _costLimit = limit;
    [self _dropOldImages];
}

@end
