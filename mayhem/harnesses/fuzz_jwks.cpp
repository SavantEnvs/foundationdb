// Fuzzes the JSON Web Key Set parser used for authorization tokens
// (fdbrpc/JsonWebKeySet.cpp: rapidjson parse, base64url decoding, RSA/EC key construction), and
// re-serializes any accepted key set (the inverse operation, toStringRef).
#include <cstddef>
#include <cstdint>
#include "fdb_fuzz_init.h"
#include "JsonWebKeySet.h" // fdbrpc/JsonWebKeySet.h (not under include/)

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	try {
		auto jwks = JsonWebKeySet::parse(StringRef(data, size), {});
		if (jwks.present()) {
			Arena arena;
			(void)jwks.get().toStringRef(arena);
		}
	} catch (Error&) {
	}
	return 0;
}
