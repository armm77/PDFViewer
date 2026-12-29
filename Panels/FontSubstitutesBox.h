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
 * FontSubstitutesBox
 *
 * The part of the Preferences panel where the fonts used in place of those that
 * a document does not embed are chosen: above, the names of the fonts with their
 * substitutes and, below, the installed fonts. Built in code.
 */
@interface FontSubstitutesBox : NSBox
{
@private
    NSTableView         *_fontsTable;
    NSTableView         *_installedTable;
    NSTextField         *_otherField;

    NSMutableArray      *_families;    /* of the first list */
    NSArray             *_installed;   /* of the second list, after Automatic */
    NSMutableDictionary *_automatic;   /* family → substitute of the table */
    NSMutableDictionary *_chosen;      /* as the preference, not saved yet */
    BOOL                 _selecting;   /* the selection is not of the user */
}

/** Shows what the preference has. */
- (void)reload;

/** Saves the choices in the preference. */
- (void)save;

@end
