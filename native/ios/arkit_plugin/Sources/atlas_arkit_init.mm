// ATLAS AR — Objective-C++ bridge that registers the Swift AtlasARKit object as
// the Godot "AtlasARKit" engine singleton.
//
// Build: link AtlasARKit.swift + this file against the Godot 4.3 iOS headers
// (see native/ios/build_ios_plugins.sh and documentation/IOS_BUILD.md).
// The C entry point name matches `initialization = "atlas_arkit_init"` in AtlasARKit.gdip.

#include "core/config/engine.h"
#include "core/object/class_db.h"
#include "core/object/object.h"
#include "core/string/ustring.h"
#include "core/variant/array.h"
#include "core/variant/dictionary.h"
#include "core/variant/variant.h"

#ifdef __OBJC__
#import <Foundation/Foundation.h>

@class AtlasARKit;

// Swift class exposed to Objective-C via @objc(AtlasARKit).
@interface AtlasARKit : NSObject
- (int)initialize_ar;
- (BOOL)start_camera;
- (void)stop_camera;
- (NSDictionary *)get_camera_frame;
- (NSDictionary *)get_device_pose;
- (int)get_tracking_state;
- (NSArray *)get_detected_planes;
- (NSDictionary *)get_camera_intrinsics;
- (NSDictionary *)get_platform_info;
- (NSDictionary *)get_capabilities;
- (void)set_frame_width:(int)width;
@end

// Converts a JSON-compatible NSDictionary/NSArray graph to a Godot Variant.
static Variant ns_to_variant(id obj) {
	if (obj == nil || obj == (id)[NSNull null]) {
		return Variant();
	}
	if ([obj isKindOfClass:[NSNumber class]]) {
		NSNumber *n = (NSNumber *)obj;
		const char *type = [n objCType];
		if (type != nullptr && (type[0] == 'c' || type[0] == 'B')) {
			return Variant((bool)[n boolValue]);
		}
		double d = [n doubleValue];
		double rounded = (double)(long long)d;
		if (d == rounded && type != nullptr && (type[0] == 'i' || type[0] == 'q' || type[0] == 'l')) {
			return Variant((int64_t)rounded);
		}
		return Variant(d);
	}
	if ([obj isKindOfClass:[NSString class]]) {
		return Variant(String::utf8([(NSString *)obj UTF8String]));
	}
	if ([obj isKindOfClass:[NSData class]]) {
		NSData *data = (NSData *)obj;
		PackedByteArray bytes;
		bytes.resize((int64_t)data.length);
		if (data.length > 0) {
			memcpy(bytes.ptrw(), data.bytes, data.length);
		}
		return Variant(bytes);
	}
	if ([obj isKindOfClass:[NSArray class]]) {
		NSArray *arr = (NSArray *)obj;
		Array out;
		for (id item in arr) {
			out.append(ns_to_variant(item));
		}
		return Variant(out);
	}
	if ([obj isKindOfClass:[NSDictionary class]]) {
		NSDictionary *dict = (NSDictionary *)obj;
		Dictionary out;
		for (id key in dict) {
			if ([key isKindOfClass:[NSString class]]) {
				out[String::utf8([(NSString *)key UTF8String])] = ns_to_variant([dict objectForKey:key]);
			}
		}
		return Variant(out);
	}
	return Variant();
}
#endif

class AtlasARKitBridge : public Object {
	GDCLASS(AtlasARKitBridge, Object);

#ifdef __OBJC__
	AtlasARKit *impl = nil;
#endif

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("initialize_ar"), &AtlasARKitBridge::initialize_ar);
		ClassDB::bind_method(D_METHOD("start_camera"), &AtlasARKitBridge::start_camera);
		ClassDB::bind_method(D_METHOD("stop_camera"), &AtlasARKitBridge::stop_camera);
		ClassDB::bind_method(D_METHOD("get_camera_frame"), &AtlasARKitBridge::get_camera_frame);
		ClassDB::bind_method(D_METHOD("get_device_pose"), &AtlasARKitBridge::get_device_pose);
		ClassDB::bind_method(D_METHOD("get_tracking_state"), &AtlasARKitBridge::get_tracking_state);
		ClassDB::bind_method(D_METHOD("get_detected_planes"), &AtlasARKitBridge::get_detected_planes);
		ClassDB::bind_method(D_METHOD("get_camera_intrinsics"), &AtlasARKitBridge::get_camera_intrinsics);
		ClassDB::bind_method(D_METHOD("get_platform_info"), &AtlasARKitBridge::get_platform_info);
		ClassDB::bind_method(D_METHOD("get_capabilities"), &AtlasARKitBridge::get_capabilities);
		ClassDB::bind_method(D_METHOD("set_frame_width", "width"), &AtlasARKitBridge::set_frame_width);
	}

public:
	AtlasARKitBridge() {
#ifdef __OBJC__
		impl = [[AtlasARKit alloc] init];
#endif
	}

	int initialize_ar() {
#ifdef __OBJC__
		return (int)[impl initialize_ar];
#else
		return 1;
#endif
	}

	bool start_camera() {
#ifdef __OBJC__
		return [impl start_camera] ? true : false;
#else
		return false;
#endif
	}

	void stop_camera() {
#ifdef __OBJC__
		[impl stop_camera];
#endif
	}

	Dictionary get_camera_frame() {
#ifdef __OBJC__
		return ns_to_variant([impl get_camera_frame]);
#else
		return Dictionary();
#endif
	}

	Dictionary get_device_pose() {
#ifdef __OBJC__
		return ns_to_variant([impl get_device_pose]);
#else
		return Dictionary();
#endif
	}

	int get_tracking_state() {
#ifdef __OBJC__
		return (int)[impl get_tracking_state];
#else
		return 0;
#endif
	}

	Array get_detected_planes() {
#ifdef __OBJC__
		return ns_to_variant([impl get_detected_planes]);
#else
		return Array();
#endif
	}

	Dictionary get_camera_intrinsics() {
#ifdef __OBJC__
		return ns_to_variant([impl get_camera_intrinsics]);
#else
		return Dictionary();
#endif
	}

	Dictionary get_platform_info() {
#ifdef __OBJC__
		return ns_to_variant([impl get_platform_info]);
#else
		return Dictionary();
#endif
	}

	Dictionary get_capabilities() {
#ifdef __OBJC__
		return ns_to_variant([impl get_capabilities]);
#else
		return Dictionary();
#endif
	}

	void set_frame_width(int width) {
#ifdef __OBJC__
		[impl set_frame_width:width];
#endif
	}
};

extern "C" {

// Called by Godot when the plugin is loaded (see AtlasARKit.gdip).
void atlas_arkit_init() {
	Engine::get_singleton()->register_singleton("AtlasARKit", memnew(AtlasARKitBridge));
}

// Called by Godot when the plugin is unloaded.
void atlas_arkit_deinit() {
	Engine::get_singleton()->unregister_singleton("AtlasARKit");
	AtlasARKitBridge *bridge = Object::cast_to<AtlasARKitBridge>(Engine::get_singleton()->get_singleton("AtlasARKit"));
	if (bridge != nullptr) {
		memdelete(bridge);
	}
}

} // extern "C"
