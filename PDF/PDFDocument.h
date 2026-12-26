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

extern NSString * const PDFDocumentErrorDomain;

typedef NS_ENUM(NSInteger, PDFDocumentErrorCode) {
    PDFDocumentErrorInvalidPath      = 1,
    PDFDocumentErrorOpenFailed       = 2,
    PDFDocumentErrorEmptyDoc         = 3,
    PDFDocumentErrorPasswordRequired = 4,   /* encrypted: no password, or a wrong one */
};

@interface PDFDocument : NSObject
{
@private
    void       *_popplerDoc;   /* PopplerDocument* — opaque to callers */
    NSString   *_filePath;
    NSString   *_password;     /* the one that opened the file, or nil */
    NSInteger   _pageCount;
    NSSize      _largestPageSize;   /* zero until it is asked for */

    /* Lazy page cache: index → PDFPage */
    NSMutableArray *_pages;

    NSString   *_title;
    NSString   *_author;
    NSString   *_subject;
    NSString   *_keywords;
    NSString   *_creator;
    NSString   *_producer;
    NSDate     *_creationDate;
    NSDate     *_modificationDate;
}

@property (nonatomic, readonly) NSInteger pageCount;
@property (nonatomic, readonly, copy) NSString *filePath;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *author;
@property (nonatomic, readonly, copy) NSString *subject;
@property (nonatomic, readonly, copy) NSString *keywords;
@property (nonatomic, readonly, copy) NSString *creator;
@property (nonatomic, readonly, copy) NSString *producer;
@property (nonatomic, readonly, copy) NSDate   *creationDate;
@property (nonatomic, readonly, copy) NSDate   *modificationDate;

/** The password that opened the document; nil when it did not need one. */
@property (nonatomic, readonly, copy) NSString *password;

- (instancetype)initWithPath:(NSString *)path error:(NSError **)error;
- (instancetype)initWithPath:(NSString *)path
                    password:(NSString *)password
                       error:(NSError **)error;
- (NSSize)pageSizeAtIndex:(NSInteger)index;

/** The width of the widest page and the height of the tallest one. */
- (NSSize)largestPageSize;
- (PDFPage *)pageAtIndex:(NSInteger)index;
- (NSArray *)fontInfos;

@end
