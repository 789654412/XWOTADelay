/*
 * 小旺数码 · 延迟升级 - 统一离线授权模块
 * Copyright (C) 2027 xiaowang
 * GPL-3.0-or-later
 *
 * 一机一码离线激活（无网络请求、无上报）：
 * 设备码 = SHA256(IDFV + "|" + salt) 前 8 字节，16 位大写十六进制 XXXX-XXXX-XXXX-XXXX
 * 激活码 = HMAC-SHA256(本软件独立密钥, 带连字符设备码) 前 8 字节，格式同上
 * 与「小旺数码 · 发码」网页 engine: "hmac16" 逐字节一致。
 */

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CBNLicense : NSObject

@property (class, nonatomic, readonly, strong) CBNLicense *shared;

- (NSString *)deviceCode;
- (NSString *)currentDeviceCode;
- (BOOL)isActivated;
- (BOOL)checkActivated;
- (nullable NSString *)activationSummary;
- (nullable NSString *)activationSummaryText;
- (BOOL)activateWithCode:(NSString *)code error:(NSString * _Nullable * _Nullable)errMsg;
- (void)deactivate;
- (NSDictionary<NSString *, NSString *> *)deviceInfo;

@end

NS_ASSUME_NONNULL_END
