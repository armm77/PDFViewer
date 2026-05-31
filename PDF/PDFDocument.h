/*
    Project: PDFViewer
    Copyright (C) 2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <Foundation/Foundation.h>

@class PDFPage;

/**
 * PDFDocument
 *
 * Wraps a PopplerDocument and exposes pages as PDFPage objects.
 * Metadata is loaded eagerly on init; pages are vended lazily.
 *
 * Thread safety: all methods must be called from the main thread
 * unless explicitly documented otherwise.
 */
@interface PDFDocument : NSObject
{
@private
    void       *_popplerDoc;   /* PopplerDocument* — opaque to callers */
    NSString   *_filePath;
    NSInteger   _pageCount;

    /* Lazy page cache: index → PDFPage */
    NSMutableArray *_pages;

    /* Metadata */
    NSString   *_title;
    NSString   *_author;
    NSString   *_subject;
    NSString   *_creator;
    NSString   *_producer;
    NSDate     *_creationDate;
    NSDate     *_modificationDate;
}

/** Absolute path of the PDF file on disk. */
@property (nonatomic, readonly, copy) NSString *filePath;

/** Total number of pages in the document. */
@property (nonatomic, readonly) NSInteger pageCount;

/** Document metadata — may be nil if not embedded in the file. */
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *author;
@property (nonatomic, readonly, copy) NSString *subject;
@property (nonatomic, readonly, copy) NSString *creator;
@property (nonatomic, readonly, copy) NSString *producer;
@property (nonatomic, readonly, copy) NSDate   *creationDate;
@property (nonatomic, readonly, copy) NSDate   *modificationDate;

/**
 * Designated initialiser.
 *
 * @param path  Absolute path to the PDF file.
 * @param error On failure, populated with a localised description.
 * @return      A new PDFDocument, or nil on error.
 */
- (instancetype)initWithPath:(NSString *)path error:(NSError **)error;

/**
 * Returns the size in PDF points of the first page.
 * Returns NSZeroSize if the document has no pages.
 * Use this instead of [[doc pageAtIndex:0] pointSize] to avoid
 * compiler ambiguity with NSFont's -pointSize (CGFloat).
 */
- (NSSize)firstPageSize;

/**
 * Returns the size in PDF points of the page at @a index.
 * Returns NSZeroSize if @a index is out of range.
 * Avoids the NSFont -pointSize (CGFloat) ambiguity.
 */
- (NSSize)pageSizeAtIndex:(NSInteger)index;

/**
 * Returns the PDFPage at the given zero-based index.
 * Returns nil and logs a warning if @a index is out of range.
 */
- (PDFPage *)pageAtIndex:(NSInteger)index;

/**
 * Returns an array of NSDictionary with keys:
 *   @"font"     — font name as embedded in the PDF (NSString)
 *   @"type"     — font type string, e.g. "Type 1", "TrueType" (NSString)
 *   @"used"     — substitution font name reported by Poppler (NSString)
 */
- (NSArray *)fontInfos;

@end
