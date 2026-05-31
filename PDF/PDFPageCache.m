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

/* ── Cache key helper ────────────────────────────────────────────── */

/**
 * Returns a string key that uniquely identifies a rendered image.
 * Format: "<documentPath>|<pageIndex>|<width>"
 */
static inline NSString *
CacheKeyForPage(PDFPage *page, CGFloat width, NSString *documentPath)
{
    return [NSString stringWithFormat:@"%@|%ld|%.0f",
            documentPath, (long)[page index], width];
}

/* ── Implementation ──────────────────────────────────────────────── */

static PDFPageCache *sharedCacheInstance = nil;

@implementation PDFPageCache

+ (instancetype)sharedCache
{
    if (sharedCacheInstance == nil) {
        sharedCacheInstance = [[PDFPageCache alloc] init];
        }
    return sharedCacheInstance;
}

- (instancetype)init
{
    self = [super init];
    if (self == nil) {
        return nil;
    }

    _cache           = [[NSCache alloc] init];
    _keysByDocument  = [[NSMutableDictionary alloc] init];
    [_cache setName:@"PDFPageCache"];
    [self reloadCostLimitFromDefaults];

    return self;
}

/* dealloc not needed — ARC releases _cache and _keysByDocument automatically. */

/* ── Public API ── */

- (NSImage *)cachedImageForPage:(PDFPage *)page width:(CGFloat)width
{
    NSParameterAssert(page != nil);

    /* We need the document path to build a unique key, but PDFPage does not
     * hold a back-reference to its document. Use a path-independent key
     * (empty string) for lookup; invalidation by path uses _keysByDocument. */
    NSString *key = CacheKeyForPage(page, width, @"");
    return [_cache objectForKey:key];
}

- (void)cacheImage:(NSImage *)image
           forPage:(PDFPage *)page
             width:(CGFloat)width
{
    NSParameterAssert(image != nil);
    NSParameterAssert(page  != nil);

    NSString  *key  = CacheKeyForPage(page, width, @"");
    NSSize     size = [image size];
    NSInteger  cost = (NSInteger)(size.width * size.height * 4.0);

    [_cache setObject:image forKey:key cost:cost];
    /* _keysByDocument tracking is intentionally omitted here because
     * PDFPage has no back-reference to its document path.
     * invalidateAll is used instead when a document closes. */
}

- (void)invalidateEntriesForDocumentPath:(NSString *)path
{
    NSParameterAssert(path != nil);

    NSArray *keys = [_keysByDocument objectForKey:path];
    for (NSString *key in keys) {
        [_cache removeObjectForKey:key];
    }
    [_keysByDocument removeObjectForKey:path];
}

- (void)invalidateAll
{
    [_cache removeAllObjects];
    [_keysByDocument removeAllObjects];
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
