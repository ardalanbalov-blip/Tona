// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MisoCrashGuard.h @ 2c4107c7
// TonaCrashGuard.h — public ObjC interface callable from Swift.
//
// Bridges NSException-raising AVAudioEngine APIs into a Swift-friendly
// form. Without this wrapper, any NSException thrown by
// `-connect:to:format:`, `-prepare`, or `-start` (e.g. "required condition
// is false" on a bad format) would propagate up through Swift — which
// cannot catch NSException — and SIGABRT the whole app. There is no tap
// wrapper: microphone samples reach only RoomLevelTap, through a sink node.
//
// Exposed to Swift by Tona-Bridging-Header.h. Swift sees
//   func TonaSafePerform(_ block: @escaping () -> Void) -> String?

#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

/// Runs `block` inside ObjC @try/@catch. Returns nil on success, or
/// the NSException reason string on failure. Use this for every
/// AVAudioEngine call that Swift's `throws` machinery cannot intercept
/// (`connect:to:format:`, `prepare`, `start`, `stop`, `detach:`).
NSString * _Nullable TonaSafePerform(void (^ _Nonnull block)(void));

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
