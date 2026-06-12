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

@interface PDFDocument : NSObject
{
@private
    void       *_popplerDoc;   /* PopplerDocument* — opaque to callers */
    NSString   *_filePath;
    NSInteger   _pageCount;

    /* Lazy page cache: index → PDFPage */
    NSMutableArray *_pages;

    NSString   *_title;
    NSString   *_author;
    NSString   *_subject;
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
@property (nonatomic, readonly, copy) NSString *creator;
@property (nonatomic, readonly, copy) NSString *producer;
@property (nonatomic, readonly, copy) NSDate   *creationDate;
@property (nonatomic, readonly, copy) NSDate   *modificationDate;

- (instancetype)initWithPath:(NSString *)path error:(NSError **)error;
- (NSSize)firstPageSize;
- (NSSize)pageSizeAtIndex:(NSInteger)index;
- (PDFPage *)pageAtIndex:(NSInteger)index;
- (NSArray *)fontInfos;

@end
