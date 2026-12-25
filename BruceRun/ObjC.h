// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

#import <Foundation/Foundation.h>

/// Catches an Objective-C exception instead of letting it crash the app. AVAudioPlayerNode's play() throws one if the audio engine
/// stops in the instant between checking that it is running and starting the player. Swift calls this through the Objective-C runtime
/// (objcTry in Audio.swift), so the app needs no bridging header.
@interface BRCatch : NSObject
/// Runs the block; nil if all went well, otherwise the reason the exception gave.
+ (nullable NSString *)run:(void (^ _Nonnull)(void))block;
@end
