/*
    Project: PDFViewer
    Copyright (C) 2020-2026 Andres Morales

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/
#import <AppKit/AppKit.h>

/**
 * InfoPanel
 *
 * Displays metadata for the frontmost PDF document.
 * Loaded from InfoPanel.gorm with owner = PDFViewerController.
 * The _infoPanel outlet on PDFViewerController connects to this panel.
 *
 * Outlets connected in InfoPanel.gorm:
 *   _fileNameField, _fileSizeField,
 *   _titleField, _authorField, _subjectField, _keywordsField,
 *   _creatorField, _producerField,
 *   _creationDateField, _modificationDateField,
 *   _pageSizeField, _pageCountField
 */
@interface InfoPanel : NSPanel
{
@private
    IBOutlet NSTextField *_fileNameField;
    IBOutlet NSTextField *_fileSizeField;
    IBOutlet NSTextField *_titleField;
    IBOutlet NSTextField *_authorField;
    IBOutlet NSTextField *_subjectField;
    IBOutlet NSTextField *_keywordsField;
    IBOutlet NSTextField *_creatorField;
    IBOutlet NSTextField *_producerField;
    IBOutlet NSTextField *_creationDateField;
    IBOutlet NSTextField *_modificationDateField;
    IBOutlet NSTextField *_pageSizeField;
    IBOutlet NSTextField *_pageCountField;
}

/** Refreshes all fields from the currently active document. */
- (void)refresh;

@end
