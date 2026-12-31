// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
// Reports for the developer (AuraReport.m): the screen, its view tree, the logs and the settings, sent to the server.
#import <Foundation/Foundation.h>

// A tap with three fingers anywhere sends a report. On until switched off.
#define SGKeyReportGesture @"spotifyglass.aura.reportGesture"

void SGAuraSendReport(NSString *reason);
