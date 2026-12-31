// Original Aura contributions © 2026 fuckmmw. See /NOTICE for the GPL v3 §7(b) attribution term.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Just enough protobuf wire format to edit Spotify's messages without their schemas.
@interface SPCProtoField : NSObject
@property (nonatomic) uint32_t number;
@property (nonatomic) uint32_t wireType;
@property (nonatomic, copy) NSData *raw;            // key + value, as on the wire
@property (nonatomic, copy, nullable) NSData *value; // the payload of a length-delimited field
@end

// Top-level fields in order; nil when the bytes are not a message.
NSArray<SPCProtoField *> *_Nullable SPCProtoParse(NSData *message);
void SPCProtoAppendVarint(NSMutableData *out, uint64_t value);
void SPCProtoAppendVarintField(NSMutableData *out, uint32_t number, uint64_t value);
void SPCProtoAppendBytesField(NSMutableData *out, uint32_t number, NSData *bytes);
void SPCProtoAppendStringField(NSMutableData *out, uint32_t number, NSString *string);
// Every length-delimited value equal to `old`, at any depth, replaced by `replacement` (lengths of the
// messages around it fixed up). nil when nothing matched.
NSData *_Nullable SPCProtoReplaceString(NSData *message, NSString *old, NSString *replacement);
// Every string starting with `prefix` anywhere in the bytes, in order, without duplicates.
NSArray<NSString *> *SPCProtoStringsWithPrefix(NSData *bytes, NSString *prefix);

NS_ASSUME_NONNULL_END
