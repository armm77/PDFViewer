/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import "PDFDocument.h"
#import "PDFPage.h"
#import "PDFFontSubstitutes.h"

#include <poppler/glib/poppler.h>
#include <poppler/glib/poppler-document.h>

/* Private initialiser from PDFPage so we can instantiate pages here. */
@interface PDFPage (Private)
- (instancetype)initWithPopplerPage:(PopplerPage *)page index:(NSInteger)index;
@end

/* ── Error domain ────────────────────────────────────────────────── */

NSString * const PDFDocumentErrorDomain = @"PDFDocumentErrorDomain";

/* ── Helper: GLib GDateTime → NSDate ────────────────────────────── */

/* poppler_document_get_creation_date_time() returns a GDateTime* that
 * the caller must unref. Returns nil if the document has no date. */
static NSDate *
NSDateFromGDateTime(GDateTime *dt)
{
    if (dt == NULL) {
        return nil;
    }

    gint64 unixTime = g_date_time_to_unix(dt);
    g_date_time_unref(dt);
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)unixTime];
}

/* ── Helper: gchar → NSString (transfers ownership) ─────────────── */

static NSString *
NSStringFromGCharTransfer(gchar *str)
{
    if (str == NULL) {
        return nil;
    }
    NSString *result = [NSString stringWithUTF8String:str];
    g_free(str);
    return result;
}

@implementation PDFDocument

@synthesize filePath         = _filePath;
@synthesize password         = _password;
@synthesize pageCount        = _pageCount;
@synthesize title            = _title;
@synthesize author           = _author;
@synthesize subject          = _subject;
@synthesize keywords         = _keywords;
@synthesize creator          = _creator;
@synthesize producer         = _producer;
@synthesize creationDate     = _creationDate;
@synthesize modificationDate = _modificationDate;

/* ── Designated initialiser ── */

- (instancetype)initWithPath:(NSString *)path error:(NSError **)error
{
    return [self initWithPath:path password:nil error:error];
}

- (instancetype)initWithPath:(NSString *)path
                    password:(NSString *)password
                       error:(NSError **)error
{
    NSParameterAssert(path != nil);

    if ([path length] == 0) {
        if (error) {
            *error = [NSError
                errorWithDomain:PDFDocumentErrorDomain
                           code:PDFDocumentErrorInvalidPath
                       userInfo:@{ NSLocalizedDescriptionKey :
                                   @"File path must not be empty." }];
        }
        return nil;
    }

    self = [super init];
    if (self == nil) {
        return nil;
    }

    /* poppler_document_new_from_file requires a file:// URI. GLib builds it,
     * for characters such as '#', '%' and '?' must be escaped in it. */
    if (![path isAbsolutePath]) {
        path = [[[NSFileManager defaultManager] currentDirectoryPath]
                   stringByAppendingPathComponent:path];
    }

    PDFInstallFontSubstitutes();

    GError *gerror = NULL;
    gchar  *uri    = g_filename_to_uri([path fileSystemRepresentation],
                                       NULL, &gerror);
    if (uri != NULL) {
        _popplerDoc = (void *)poppler_document_new_from_file(
                          uri, [password UTF8String], &gerror);
        g_free(uri);
    }

    if (_popplerDoc == NULL) {
        if (error) {
            NSString *msg = gerror
                ? [NSString stringWithUTF8String:gerror->message]
                : @"Unknown error opening PDF file.";
            BOOL locked = g_error_matches(gerror, POPPLER_ERROR,
                                          POPPLER_ERROR_ENCRYPTED);
            *error = [NSError
                errorWithDomain:PDFDocumentErrorDomain
                           code:locked ? PDFDocumentErrorPasswordRequired
                                       : PDFDocumentErrorOpenFailed
                       userInfo:@{ NSLocalizedDescriptionKey : msg }];
        }
        if (gerror) {
            g_error_free(gerror);
        }
        return nil;
    }

    _filePath  = [path copy];
    _password  = [password copy];
    _pageCount = (NSInteger)poppler_document_get_n_pages(
                     (PopplerDocument *)_popplerDoc);

    if (_pageCount == 0) {
        if (error) {
            *error = [NSError
                errorWithDomain:PDFDocumentErrorDomain
                           code:PDFDocumentErrorEmptyDoc
                       userInfo:@{ NSLocalizedDescriptionKey :
                                   @"The PDF file contains no pages." }];
        }
        return nil;
    }

    /* Pre-allocate slots for lazy page vending */
    _pages = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)_pageCount];
    for (NSInteger i = 0; i < _pageCount; i++) {
        [_pages addObject:[NSNull null]];
    }

    [self _loadMetadata];

    return self;
}

- (void)dealloc
{
    if (_popplerDoc != NULL) {
        g_object_unref((PopplerDocument *)_popplerDoc);
        _popplerDoc = NULL;
    }
}

/* ── Page size helper ── */

- (NSSize)pageSizeAtIndex:(NSInteger)index
{
    if (index < 0 || index >= _pageCount) {
        return NSZeroSize;
    }
    PopplerPage *page =
        poppler_document_get_page((PopplerDocument *)_popplerDoc, (int)index);
    if (page == NULL) {
        return NSZeroSize;
    }
    double w, h;
    poppler_page_get_size(page, &w, &h);
    g_object_unref(page);
    return NSMakeSize((CGFloat)w, (CGFloat)h);
}

- (NSSize)largestPageSize
{
    if (_largestPageSize.width <= 0.0) {
        for (NSInteger i = 0; i < _pageCount; i++) {
            NSSize size = [self pageSizeAtIndex:i];
            _largestPageSize.width  = MAX(_largestPageSize.width,  size.width);
            _largestPageSize.height = MAX(_largestPageSize.height, size.height);
        }
    }
    return _largestPageSize;
}

/* ── Page access ── */

- (PDFPage *)pageAtIndex:(NSInteger)index
{
    if (index < 0 || index >= _pageCount) {
        NSLog(@"PDFDocument: pageAtIndex:%ld out of range (0..%ld)",
              (long)index, (long)(_pageCount - 1));
        return nil;
    }

    id cached = [_pages objectAtIndex:(NSUInteger)index];
    if ([cached isKindOfClass:[PDFPage class]]) {
        return (PDFPage *)cached;
    }

    /* Vend a new PDFPage wrapping the underlying PopplerPage */
    PopplerPage *popplerPage =
        poppler_document_get_page((PopplerDocument *)_popplerDoc, (int)index);

    if (popplerPage == NULL) return nil;

    PDFPage *page = [[PDFPage alloc] initWithPopplerPage:popplerPage
                                                   index:index];
    g_object_unref(popplerPage);   /* PDFPage retained its own ref */

    if (page != nil) {
        page.documentKey = _filePath;   /* scope cache entries to this document */
        [_pages replaceObjectAtIndex:(NSUInteger)index withObject:page];
    }

    return [_pages objectAtIndex:(NSUInteger)index];
}

/* ── Private: metadata loading ── */

- (void)_loadMetadata
{
    PopplerDocument *doc = (PopplerDocument *)_popplerDoc;

    _title    = NSStringFromGCharTransfer(poppler_document_get_title(doc));
    _author   = NSStringFromGCharTransfer(poppler_document_get_author(doc));
    _subject  = NSStringFromGCharTransfer(poppler_document_get_subject(doc));
    _keywords = NSStringFromGCharTransfer(poppler_document_get_keywords(doc));
    _creator  = NSStringFromGCharTransfer(poppler_document_get_creator(doc));
    _producer = NSStringFromGCharTransfer(poppler_document_get_producer(doc));

    _creationDate     = NSDateFromGDateTime(
                            poppler_document_get_creation_date_time(doc));
    _modificationDate = NSDateFromGDateTime(
                            poppler_document_get_modification_date_time(doc));
}

/* ── Font information ── */

static NSString *
FontTypeString(PopplerFontType type)
{
    switch (type) {
        case POPPLER_FONT_TYPE_TYPE1:        return @"Type 1";
        case POPPLER_FONT_TYPE_TYPE1C:       return @"Type 1C";
        case POPPLER_FONT_TYPE_TYPE1COT:     return @"Type 1C (OT)";
        case POPPLER_FONT_TYPE_TYPE3:        return @"Type 3";
        case POPPLER_FONT_TYPE_TRUETYPE:     return @"TrueType";
        case POPPLER_FONT_TYPE_TRUETYPEOT:   return @"TrueType (OT)";
        case POPPLER_FONT_TYPE_CID_TYPE0:    return @"CID Type 0";
        case POPPLER_FONT_TYPE_CID_TYPE0C:   return @"CID Type 0C";
        case POPPLER_FONT_TYPE_CID_TYPE0COT: return @"CID Type 0C (OT)";
        case POPPLER_FONT_TYPE_CID_TYPE2:    return @"CID Type 2";
        case POPPLER_FONT_TYPE_CID_TYPE2OT:  return @"CID Type 2 (OT)";
        default:                             return @"Unknown";
    }
}

/** The name of a font, which the PDF may give in any encoding: nil when there is
 *  none and, when it is not UTF-8, one character for each byte. */
static NSString *
FontNameString(const char *name)
{
    if (name == NULL || *name == '\0') return nil;
    if (g_utf8_validate(name, -1, NULL)) return [NSString stringWithUTF8String:name];
    return [[NSString alloc] initWithBytes:name
                                    length:strlen(name)
                                  encoding:NSISOLatin1StringEncoding];
}

- (NSArray *)fontInfos
{
    PopplerDocument *doc    = (PopplerDocument *)_popplerDoc;
    NSMutableArray  *result = [NSMutableArray array];

    /* PopplerFontInfo owns the scan state; scan all pages at once. */
    PopplerFontInfo  *fontInfo = poppler_font_info_new(doc);
    PopplerFontsIter *iter     = NULL;

    if (fontInfo == NULL) {
        return result;
    }

    if (!poppler_font_info_scan(fontInfo, (int)_pageCount, &iter) ||
        iter == NULL) {
        g_object_unref(fontInfo);
        return result;
    }

    do {
        NSString *fontName =
            FontNameString(poppler_fonts_iter_get_name(iter)) ?: @"—";
        NSString *usedName =
            FontNameString(poppler_fonts_iter_get_substitute_name(iter)) ?: fontName;
        NSString *typeName =
            FontTypeString(poppler_fonts_iter_get_font_type(iter));

        [result addObject:@{
            @"font" : fontName,
            @"type" : typeName,
            @"used" : usedName,
        }];
    } while (poppler_fonts_iter_next(iter));

    poppler_fonts_iter_free(iter);
    g_object_unref(fontInfo);
    return [result copy];
}

@end
