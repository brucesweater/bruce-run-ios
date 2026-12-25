// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

#import "ObjC.h"

@implementation BRCatch
+ (NSString *)run:(void (^)(void))block {
    @try { block(); return nil; }
    @catch (NSException *e) { NSLog(@"BR caught %@: %@", e.name, e.reason); return e.reason ?: e.name; }
}
@end
