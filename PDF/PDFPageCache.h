/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <Foundation/Foundation.h>

@class PDFPage;

/**
 * PDFPageCache
 *
 * Maps page index + render width to pre-rendered NSImage objects.
 *
 * When the images take more than the limit, the ones used longest ago are
 * dropped. The last one is always kept, even if it is larger than the limit.
 * NSCache is not used because that of GNUstep only drops objects that conform
 * to NSDiscardableContent, so its limit has no effect on images.
 *
 * The limit defaults to 128 MB (see PDFPageCache.m); a different one can be
 * provided via the PDFPageCacheMaxCostBytes user default, read at startup.
 *
 * All methods must be called from the main thread.
 */
/** NSUserDefaults key for the user-configured cache size limit (NSInteger, bytes). */
extern NSString * const PDFPageCacheMaxCostDefaultsKey;

/** NSUserDefaults key — how the 100% zoom level is interpreted (NSInteger, a PDFViewerScaleMode). */
extern NSString * const PDFViewerScaleModeKey;

/** NSUserDefaults key — restore the last viewed page when reopening a document (BOOL). */
extern NSString * const PDFViewerRestoreLastPageKey;

/** NSUserDefaults key — view mode for the first opening of a document
 *  (NSInteger: 0 = Single Page, 1 = Continuous; matches PDFViewMode). */
extern NSString * const PDFViewerFirstTimeViewModeKey;

/** Posted (object = nil) after the user applies changes in the Preferences panel. */
extern NSString * const PDFViewerPreferencesDidChangeNotification;

/**
 * How the 100% zoom level maps physical PDF points to the screen.
 * Mirrors Preview's "Define 100% scale as" radio group.
 */
typedef NS_ENUM(NSInteger, PDFViewerScaleMode) {
    PDFViewerScaleModePixel     = 0,  /* "1 point equals 1 screen pixel"            */
    PDFViewerScaleModePrintSize = 1,  /* "Size on screen equals size on printout"   */
};

/**
 * Returns the multiplier applied on top of the logical zoom percentage so
 * that 100% honours the user's PDFViewerScaleModeKey preference:
 *   PDFViewerScaleModePixel     → 1.0
 *   PDFViewerScaleModePrintSize → screenPPI / 72.0
 *
 * The screen resolution is read from NSDeviceResolution and falls back to a
 * sensible constant when the windowing system does not report a real DPI.
 */
extern CGFloat PDFViewerScaleCalibration(void);

@interface PDFPageCache : NSObject
{
@private
    NSMutableDictionary *_images;     /* key → NSImage */
    NSMutableArray      *_keys;       /* the same keys, the last used at the end */
    NSInteger            _cost;       /* bytes taken by _images */
    NSInteger            _costLimit;
}

/**
 * Returns the shared cache instance.
 * The cache reads its size limit from NSUserDefaults on first access.
 */
+ (instancetype)sharedCache;

/**
 * The image of @a page at @a width, drawn now if it is not kept;
 * nil when it cannot be drawn.
 */
- (NSImage *)imageForPage:(PDFPage *)page width:(CGFloat)width;

/** Removes all cached entries for a given document path. */
- (void)invalidateEntriesForDocumentPath:(NSString *)path;

/**
 * Updates the maximum cache cost from NSUserDefaults.
 * Call this after the user changes the preference.
 */
- (void)reloadCostLimitFromDefaults;

@end
