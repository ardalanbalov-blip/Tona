// Kopierad (utdrag) från Misoki: Misoki/Core/Audio/MisoCrashGuard.mm @ 2c4107c7
// TonaCrashGuard.mm — see header for rationale.
//
// Pure ObjC++ (.mm) so we can add a C++ std::terminate handler
// alongside the ObjC @try/@catch wrapper. Both are needed:
//   * @try/@catch handles NSException from AVAudioEngine format
//     validation and bus connects.
//   * std::set_terminate handles C++ exceptions that don't bridge to
//     NSException (e.g. AudioToolbox sometimes throws a raw
//     std::runtime_error during format negotiation on Bluetooth
//     routes).

#import "TonaCrashGuard.h"
#import <os/log.h>
#include <exception>
#include <cxxabi.h>
#include <typeinfo>

static os_log_t tona_crash_log(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        log = os_log_create("com.enovira.tona", "crashguard");
    });
    return log;
}

#pragma mark - Safe wrappers

extern "C" NSString *TonaSafePerform(void (^block)(void)) {
    @try {
        block();
        return nil;
    } @catch (NSException *exception) {
        os_log_error(tona_crash_log(),
            "safePerform NSException: name=%{public}@ reason=%{public}@",
            exception.name, exception.reason);
        return exception.reason ?: exception.name;
    }
}

#pragma mark - C++ terminate handler install

/// Hoist uncaught C++ exceptions into os_log before abort() so a device
/// log shows the `what()` string. Chains to the previous handler, if one
/// was installed, so it still runs.
static std::terminate_handler tona_previous_terminate = nullptr;

static void tona_cpp_terminate_handler(void) {
    std::exception_ptr eptr = std::current_exception();
    if (eptr) {
        @try {
            std::rethrow_exception(eptr);
        } @catch (NSException *ex) {
            os_log_fault(tona_crash_log(),
                "uncaught NSException via terminate: name=%{public}@ reason=%{public}@",
                ex.name, ex.reason);
        } @catch (...) {
            try {
                std::rethrow_exception(eptr);
            } catch (const std::exception &ex) {
                os_log_fault(tona_crash_log(),
                    "uncaught std::exception: %{public}s", ex.what());
            } catch (...) {
                os_log_fault(tona_crash_log(),
                    "uncaught exception of unknown type");
            }
        }
    }
    if (tona_previous_terminate) {
        tona_previous_terminate();
    }
    abort();
}

@interface TonaCrashGuardInstaller : NSObject
@end

@implementation TonaCrashGuardInstaller
+ (void)load {
    tona_previous_terminate = std::set_terminate(&tona_cpp_terminate_handler);
    os_log_info(tona_crash_log(), "TonaCrashGuard installed (pre-main)");
}
@end
