// MangoOS: preloaded into COSMIC Camera on a Toughbook CF-33. libcamera calls
// every built-in USB camera "front", and the app only uses the flash with a
// "back" one, so the CF-33's rear camera (5986:2132) is relabelled.
//
// No libcamera headers: the app brings its own libcamera, which changes with
// its updates. Everything is looked up at run time; if any of it is missing,
// nothing is changed.
#include <cstdint>
#include <cstring>
#include <dlfcn.h>
#include <span>
#include <string>

namespace libcamera {
class ControlList;
class Camera
{
public:
	const ControlList &properties() const;
};
} // namespace libcamera

template<typename T>
static T lookup(void *where, const char *symbol)
{
	return reinterpret_cast<T>(dlsym(where, symbol));
}

const libcamera::ControlList &libcamera::Camera::properties() const
{
	static const auto real = lookup<const ControlList &(*)(const Camera *)>(
		RTLD_NEXT, "_ZNK9libcamera6Camera10propertiesEv");
	static const auto cameraId = lookup<const std::string &(*)(const Camera *)>(
		RTLD_DEFAULT, "_ZNK9libcamera6Camera2idB5cxx11Ev");
	static const auto find = lookup<const void *(*)(const ControlList *, unsigned int)>(
		RTLD_DEFAULT, "_ZNK9libcamera11ControlList4findEj");
	static const auto data = lookup<std::span<const uint8_t> (*)(const void *)>(
		RTLD_DEFAULT, "_ZNK9libcamera12ControlValue4dataEv");
	// A ControlId, whose first member is its number.
	static const auto location = lookup<const unsigned int *>(
		RTLD_DEFAULT, "_ZN9libcamera10properties8LocationE");

	const ControlList &list = real(this);
	if (!cameraId || !find || !data || !location ||
	    !cameraId(this).ends_with("-5986:2132"))
		return list;

	const int32_t front = 0, back = 1;
	if (const void *value = find(&list, *location)) {
		const auto bytes = data(value);
		if (bytes.size() == sizeof(back) &&
		    std::memcmp(bytes.data(), &front, sizeof(front)) == 0)
			std::memcpy(const_cast<uint8_t *>(bytes.data()), &back, sizeof(back));
	}
	return list;
}
