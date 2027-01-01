/*
 * 小旺数码 · 延迟升级 - 统一离线授权模块
 * Copyright (C) 2027 xiaowang
 * GPL-3.0-or-later
 */

#import "CBNLicense.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <UIKit/UIKit.h>
#import <sys/sysctl.h>

// 本软件独立密钥 / 盐：与「小旺数码 · 发码」PRODUCTS 中本产品一行保持一致
static NSString * const kCBNLicenseHMACKey = @"XWOTADelay-LIC-2027-ZIV9uX9JzNFKz7KI";
static NSString * const kCBNLicenseSalt    = @"XWOTADelay.License.v1.vGjZv9SSWYCM";

static NSString * const kCBNLicenseKeychainService = @"com.xiaowang.otadelay.license";
static NSString * const kCBNLicenseKeychainAccount = @"activation";

#pragma mark - 哈希 / 格式化

static NSString *CBNSHA256Hex(NSData *data) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *out = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [out appendFormat:@"%02x", digest[i]];
    return out;
}

static NSString *CBNFormatDeviceCode(NSString *hex16) {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSInteger i = 0; i + 4 <= hex16.length; i += 4) {
        [parts addObject:[hex16 substringWithRange:NSMakeRange(i, 4)]];
    }
    return [parts componentsJoinedByString:@"-"];
}

static NSString *CBNShortLicenseCode(NSString *deviceCode) {
    NSData *key = [kCBNLicenseHMACKey dataUsingEncoding:NSUTF8StringEncoding];
    NSData *msg = [deviceCode dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, msg.bytes, msg.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:16];
    for (int i = 0; i < 8; i++) [hex appendFormat:@"%02X", digest[i]];
    return CBNFormatDeviceCode(hex);
}

#pragma mark - Keychain

static NSString *CBNKeychainRead(void) {
    NSDictionary *q = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kCBNLicenseKeychainService,
        (__bridge id)kSecAttrAccount: kCBNLicenseKeychainAccount,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne
    };
    CFTypeRef item = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &item);
    if (st != errSecSuccess || item == NULL) return nil;
    NSData *d = (__bridge_transfer NSData *)item;
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

static void CBNKeychainDelete(void) {
    NSDictionary *q = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kCBNLicenseKeychainService,
        (__bridge id)kSecAttrAccount: kCBNLicenseKeychainAccount
    };
    SecItemDelete((__bridge CFDictionaryRef)q);
}

static void CBNKeychainSave(NSString *value) {
    CBNKeychainDelete();
    NSData *d = [value dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *q = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kCBNLicenseKeychainService,
        (__bridge id)kSecAttrAccount: kCBNLicenseKeychainAccount,
        (__bridge id)kSecValueData: d,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlock
    };
    SecItemAdd((__bridge CFDictionaryRef)q, NULL);
}

#pragma mark - CBNLicense

@implementation CBNLicense

+ (instancetype)shared {
    static CBNLicense *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[CBNLicense alloc] init]; });
    return inst;
}

- (NSString *)deviceCode {
    return [self currentDeviceCode];
}

- (NSString *)currentDeviceCode {
    NSString *idfv = [UIDevice currentDevice].identifierForVendor.UUIDString ?: @"";
    NSString *raw = [NSString stringWithFormat:@"%@|%@", idfv, kCBNLicenseSalt];
    NSString *hex = CBNSHA256Hex([raw dataUsingEncoding:NSUTF8StringEncoding]);
    return CBNFormatDeviceCode([hex substringToIndex:16].uppercaseString);
}

- (NSString *)_deviceModel {
    char buf[64] = {0};
    size_t len = sizeof(buf);
    if (sysctlbyname("hw.model", buf, &len, NULL, 0) == 0 && buf[0]) {
        return [NSString stringWithUTF8String:buf];
    }
    return [UIDevice currentDevice].model ?: @"Unknown";
}

- (NSDictionary<NSString *, NSString *> *)deviceInfo {
    return @{
        @"device_code": [self deviceCode],
        @"idfv": [UIDevice currentDevice].identifierForVendor.UUIDString ?: @"",
        @"model": [self _deviceModel],
        @"device_name": [UIDevice currentDevice].model ?: @"iPhone",
        @"system_version": [UIDevice currentDevice].systemVersion ?: @"",
        @"app_version": [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"1.0.0"
    };
}

- (BOOL)_verifyCode:(NSString *)code {
    if (code.length == 0) return NO;
    NSString *clean = [[[code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                        stringByReplacingOccurrencesOfString:@" " withString:@""] uppercaseString];
    NSString *hex = [clean stringByReplacingOccurrencesOfString:@"-" withString:@""];
    if (hex.length != 16) return NO;
    NSString *expected = CBNShortLicenseCode([self deviceCode]);
    return [CBNFormatDeviceCode(hex) isEqualToString:expected];
}

- (BOOL)isActivated {
    return [self checkActivated];
}

- (BOOL)checkActivated {
    return [self _verifyCode:CBNKeychainRead()];
}

- (NSString *)activationSummary {
    return [self activationSummaryText];
}

- (NSString *)activationSummaryText {
    return [self checkActivated] ? @"已激活 · 永久授权" : nil;
}

- (BOOL)activateWithCode:(NSString *)code error:(NSString * _Nullable * _Nullable)errMsg {
    NSString *clean = [[[code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                        stringByReplacingOccurrencesOfString:@" " withString:@""] uppercaseString];
    NSString *hex = [clean stringByReplacingOccurrencesOfString:@"-" withString:@""];
    if (hex.length != 16) {
        if (errMsg) *errMsg = @"激活码格式不正确，应为 16 位（XXXX-XXXX-XXXX-XXXX）。";
        return NO;
    }
    clean = CBNFormatDeviceCode(hex);
    if (![self _verifyCode:clean]) {
        if (errMsg) *errMsg = @"激活码无效，请核对设备码后重新获取。";
        return NO;
    }
    CBNKeychainSave(clean);
    return YES;
}

- (void)deactivate {
    CBNKeychainDelete();
}

@end
