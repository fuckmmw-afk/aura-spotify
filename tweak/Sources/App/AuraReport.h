// Reports for the developer (AuraReport.m): the screen, its view tree, the logs and the settings, sent to the server.
#import <Foundation/Foundation.h>

// A tap with three fingers anywhere sends a report. On until switched off.
#define SGKeyReportGesture @"spotifyglass.aura.reportGesture"

void SGAuraSendReport(NSString *reason);
