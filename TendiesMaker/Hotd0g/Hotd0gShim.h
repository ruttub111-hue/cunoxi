






/*
     hotd0g - A sandbox escape for iOS 15.0 - 27.3 (RC).
     Copyright (C) 2026 Simon Münch (lostfnm)

     This program is free software: you can redistribute it and/or modify
     it under the terms of the GNU General Public License as published by
     the Free Software Foundation, either version 3 of the License, or
     (at your option) any later version.

     This program is distributed in the hope that it will be useful,
     but WITHOUT ANY WARRANTY; without even the implied warranty of
     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
     GNU General Public License for more details.

     You should have received a copy of the GNU General Public License
     along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

#ifndef Hotd0gShim_h
#define Hotd0gShim_h

// hotd0g sandbox escape shim, based on swiss-knife's Hotd0gShim.h / Hotd0gShim.m
// (https://github.com/werpon2k16/swiss-knife, AGPL-3.0) which in turn is based on
// hotd0g by Simon Munch (lostfnm), GPL-3.0.
// The write/launch helpers at the bottom were added for TendiesMaker.

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

NS_ASSUME_NONNULL_BEGIN

void hd_set_logger(void (^log)(NSString *line));

NSDictionary *hd_connect(void);
NSDictionary *hd_grant(NSString *path);

NSDictionary *hd_status(NSString *path);
NSDictionary *hd_list(NSString *path);
NSDictionary *hd_read(NSString *path, unsigned long long offset, unsigned long long maxBytes);

NSDictionary *hd_identity(void);

NSDictionary *hd_fid_grant(NSString *path);
NSDictionary *hd_photos_grant(NSString *path);

// Write/launch primitives used for PosterBoard descriptors and PosterBoard cache cleanup.
// They work in-process after a hotd0g grant has extended the sandbox for the target tree.
NSDictionary *hd_mkdir(NSString *path);
NSDictionary *hd_write(NSString *path, NSData *data);
NSDictionary *hd_delete(NSString *path);
NSDictionary *hd_open_posterboard(void);

// Display resolution (Custom Display) helpers: crash a launchd XPC service so
// launchd respawns it (used to flush preferences and restart the display
// stack), and run killall to terminate SpringBoard. Ported from swiss-knife
// (helpers.m, AGPL-3.0).
void hd_xpc_crash_service(const char *service_name);
void hd_kill_process(const char *name, const char *signal);

// Status Bar (port of Nugget's StatusBarOverrideData layout, GPL-3.0,
// https://github.com/leminlimez/Nugget). Updates the binary
// /private/var/mobile/Library/SpringBoard/statusBarOverrides file.
// Passing nil text clears the primary carrier override and keeps all other
// fields from `existing` (or zeros when `existing` is nil).
NSData * _Nullable hd_statusbar_set_carrier(NSData * _Nullable existing, NSString * _Nullable text);
NSString * _Nullable hd_statusbar_get_carrier(NSData * _Nullable existing);

NS_ASSUME_NONNULL_END

#endif
