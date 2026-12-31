// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <Foundation/Foundation.h>
#import "SpotCloud/SoundCloud/SPCModels.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const SPCAlbumName;        // "SoundCloud"
extern NSString *const SPCCacheLimitKey;    // NSUserDefaults "spotcloud.cache.limitMB", default 1024

// spotify:local:<artist>:<album>:<title>:<seconds>, each part form-encoded the way Spotify does.
NSString *SPCLocalURI(NSString *artist, NSString *album, NSString *title, NSInteger seconds);

// A SoundCloud track SpotCloud has shown (in search) or saved: what is needed to fetch it again and to
// recognise it by its spotify:local: URI. Persisted in Library/Application Support/SpotCloud/catalog.json.
@interface SPCEntry : NSObject
@property (nonatomic) long long trackID;
@property (nonatomic, copy) NSString *title;      // with " (SC)", as tagged and shown
@property (nonatomic, copy) NSString *artist;
@property (nonatomic) NSInteger seconds;
@property (nonatomic, copy, nullable) NSString *artworkURL;
@property (nonatomic, copy) NSString *uri;        // the URI SpotCloud put in the search results
@property (nonatomic, copy, nullable) NSString *indexedURI; // the URI Spotify's local files gave the file
@property (nonatomic, copy, nullable) NSString *file;       // file name in Documents/SoundCloud
@property (nonatomic) unsigned long long size;
@property (nonatomic) NSTimeInterval lastUsed;
@end

// Thread-safe.
@interface SPCLibrary : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSString *tracksDirectory;  // Documents/SoundCloud
- (SPCEntry *)registerTrack:(SPCTrack *)track;
- (nullable SPCEntry *)entryForURI:(NSString *)uri;
- (nullable SPCEntry *)entryForID:(long long)trackID;
// The saved file when it is still on disk.
- (nullable NSString *)pathForEntry:(SPCEntry *)entry;
- (void)entry:(SPCEntry *)entry savedAs:(NSString *)fileName size:(unsigned long long)size;
- (void)entry:(SPCEntry *)entry indexedAs:(NSString *)uri;
- (void)touch:(SPCEntry *)entry;
// Deletes the least recently used files until the total fits the limit; never `keep`.
- (void)evictKeeping:(nullable NSSet<NSNumber *> *)keep;
- (unsigned long long)cachedBytes;
- (void)removeAllFiles;
@end

NS_ASSUME_NONNULL_END
