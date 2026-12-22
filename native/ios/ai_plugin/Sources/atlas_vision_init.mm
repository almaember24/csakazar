// ATLAS AR — Objective-C++ bridge that registers the Swift AtlasVision object as
// the Godot "AtlasVision" engine singleton on iOS.
//
// Build: link AtlasVision.swift + this file against the Godot 4.3 iOS headers
// (see native/ios/build_ios_plugins.sh and documentation/IOS_BUILD.md).
// The C entry point name matches `initialization = "atlas_vision_init"` in AtlasVision.gdip.

#include "core/config/engine.h"
#include "core/object/class_db.h"
#include "core/object/object.h"
#include "core/string/ustring.h"
#include "core/variant/array.h"
#include "core/variant/dictionary.h"
#include "core/variant/variant.h"

#ifdef __OBJC__
#import <Foundation/Foundation.h>

@interface AtlasVision : NSObject
- (NSString *)get_backend_name;
- (BOOL)initialize_model:(NSString *)modelPath poseModelPath:(NSString *)posePath;
- (NSDictionary *)get_model_info;
- (double)get_inference_time;
- (NSArray *)process_frame:(NSData *)rgba width:(int)width height:(int)height;
@end

static Variant v_ns_to_variant(id obj) {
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
	if ([obj isKindOfClass:[NSArray class]]) {
		Array out;
		for (id item in (NSArray *)obj) {
			out.append(v_ns_to_variant(item));
		}
		return Variant(out);
	}
	if ([obj isKindOfClass:[NSDictionary class]]) {
		Dictionary out;
		NSDictionary *dict = (NSDictionary *)obj;
		for (id key in dict) {
			if ([key isKindOfClass:[NSString class]]) {
				out[String::utf8([(NSString *)key UTF8String])] = v_ns_to_variant([dict objectForKey:key]);
			}
		}
		return Variant(out);
	}
	return Variant();
}
#endif

class AtlasVisionBridge : public Object {
	GDCLASS(AtlasVisionBridge, Object);

#ifdef __OBJC__
	AtlasVision *impl = nil;
#endif

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("get_backend_name"), &AtlasVisionBridge::get_backend_name);
		ClassDB::bind_method(D_METHOD("initialize_model", "model_path", "pose_model_path"), &AtlasVisionBridge::initialize_model, DEFVAL(""));
		ClassDB::bind_method(D_METHOD("get_model_info"), &AtlasVisionBridge::get_model_info);
		ClassDB::bind_method(D_METHOD("get_inference_time"), &AtlasVisionBridge::get_inference_time);
		ClassDB::bind_method(D_METHOD("process_frame", "rgba", "width", "height"), &AtlasVisionBridge::process_frame);
	}

public:
	AtlasVisionBridge() {
#ifdef __OBJC__
		impl = [[AtlasVision alloc] init];
#endif
	}

	String get_backend_name() {
#ifdef __OBJC__
		NSString *name = [impl get_backend_name];
		return name != nil ? String::utf8([name UTF8String]) : String("unavailable");
#else
		return String("unavailable");
#endif
	}

	bool initialize_model(const String &model_path, const String &pose_model_path = String()) {
#ifdef __OBJC__
		NSString *m = [NSString stringWithUTF8String:model_path.utf8().get_data()];
		NSString *p = [NSString stringWithUTF8String:pose_model_path.utf8().get_data()];
		return [impl initialize_model:m poseModelPath:p] ? true : false;
#else
		return false;
#endif
	}

	Dictionary get_model_info() {
#ifdef __OBJC__
		return v_ns_to_variant([impl get_model_info]);
#else
		return Dictionary();
#endif
	}

	double get_inference_time() {
#ifdef __OBJC__
		return [impl get_inference_time];
#else
		return 0.0;
#endif
	}

	Array process_frame(const PackedByteArray &rgba, int width, int height) {
#ifdef __OBJC__
		NSData *data = [NSData dataWithBytes:rgba.ptr() length:(NSUInteger)rgba.size()];
		return v_ns_to_variant([impl process_frame:data width:width height:height]);
#else
		return Array();
#endif
	}
};

extern "C" {

void atlas_vision_init() {
	Engine::get_singleton()->register_singleton("AtlasVision", memnew(AtlasVisionBridge));
}

void atlas_vision_deinit() {
	Engine::get_singleton()->unregister_singleton("AtlasVision");
	AtlasVisionBridge *bridge = Object::cast_to<AtlasVisionBridge>(Engine::get_singleton()->get_singleton("AtlasVision"));
	if (bridge != nullptr) {
		memdelete(bridge);
	}
}

} // extern "C"
