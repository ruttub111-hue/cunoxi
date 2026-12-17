//
//  Hotd0gShim.h
//  TendiesMaker
//
//  Integration of hotd0g by Simon Münch (lostfnm), GPL-3.0.
//  https://github.com/lostfnm/hotd0g
//

#ifndef Hotd0gShim_h
#define Hotd0gShim_h

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

void hd_set_logger(void (^log)(NSString *line));

NSDictionary *hd_connect(void);
NSDictionary *hd_grant(NSString *path);         // resolve a caller bookmark -> scope

NSDictionary *hd_status(NSString *path);
NSDictionary *hd_list(NSString *path);
NSDictionary *hd_read(NSString *path, unsigned long long offset, unsigned long long maxBytes);

NSDictionary *hd_identity(void);

NSDictionary *hd_fid_grant(NSString *path);     // LocalStorage route, fid=<inode>
NSDictionary *hd_photos_grant(NSString *path);  // PhotosFileProvider route, relative traversal

// Write primitives added for TendiesMaker: run after a scope for the target tree
// has been consumed, so the process can create and write inside it.
NSDictionary *hd_mkdir(NSString *path);
NSDictionary *hd_write(NSString *path, NSData *data);
NSDictionary *hd_delete(NSString *path);
NSDictionary *hd_open_posterboard(void);

NS_ASSUME_NONNULL_END

#endif /* Hotd0gShim_h */
