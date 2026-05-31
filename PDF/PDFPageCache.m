/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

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
NSString * const PDFViewerDefaultZoomKey        = @"PDFViewerDefaultZoom";

/* ── Cache key helper ────────────────────────────────────────────── */

/**
 * Returns a string key that uniquely identifies a rendered image.
 * Format: "<pageIndex>|<width>"
 *
 * Note: PDFPage holds no back-reference to its document, so the key
 * does not include a document path. Per-document invalidation falls
 * back to invalidateAll via invalidateEntriesForDocumentPath:.
 */
static inline NSString *
CacheKeyForPage(PDFPage *page, CGFloat width)
{
    return [NSString stringWithFormat:@"%ld|%.0f",
            (long)[page index], width];
}

/* ── Implementation ──────────────────────────────────────────────── */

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

    _cache = [[NSCache alloc] init];
    [_cache setName:@"PDFPageCache"];
    [self reloadCostLimitFromDefaults];

    return self;
}

/* dealloc not needed — ARC releases _cache automatically. */

/* ── Public API ── */

- (NSImage *)cachedImageForPage:(PDFPage *)page width:(CGFloat)width
{
    NSParameterAssert(page != nil);
    NSString *key = CacheKeyForPage(page, width);
    return [_cache objectForKey:key];
}

- (void)cacheImage:(NSImage *)image
           forPage:(PDFPage *)page
             width:(CGFloat)width
{
    NSParameterAssert(image != nil);
    NSParameterAssert(page  != nil);

    NSString  *key  = CacheKeyForPage(page, width);
    NSSize     size = [image size];
    NSInteger  cost = (NSInteger)(size.width * size.height * 4.0);

    [_cache setObject:image forKey:key cost:cost];
}

/** Removes all cached entries for a given document path.
 *  PDFPage has no back-reference to its document, so keys are not
 *  tracked per-path. This invalidates the entire cache, which is safe
 *  because documents are always opened one at a time in this app. */
- (void)invalidateEntriesForDocumentPath:(NSString *)path
{
    NSParameterAssert(path != nil);
    [_cache removeAllObjects];
}

- (void)invalidateAll
{
    [_cache removeAllObjects];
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

    [_cache setTotalCostLimit:limit];
}

@end
