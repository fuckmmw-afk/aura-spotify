// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Spotify's Cosmos Esperanto transport, captured from Spotify's own calls (SPCEsperantoHook), so SpotCloud
// can call the core's services (local files) the same way Spotify does.
void SPCEsperantoSetCosmosTransport(id transport);
BOOL SPCEsperantoReady(void);
// One request, one response (nil on timeout or when no transport was seen yet). Completion on a global queue.
void SPCEsperantoCall(NSString *service, NSString *method, NSData *payload, NSTimeInterval timeout,
                     void (^completion)(NSData *_Nullable response));

// Local files (spotify.local_files_esperanto.proto.LocalFiles).
void SPCLocalFilesEnableDocuments(void);
// Waits (up to `timeout`) until Spotify's scanner has the file tagged with this title, and answers its URI.
void SPCLocalFilesFindURI(NSString *title, NSString *artist, NSTimeInterval timeout, void (^completion)(NSString *_Nullable uri));

NS_ASSUME_NONNULL_END
