// Fuzzes the tuple-layer key decoder (fdbclient/Tuple.cpp): Tuple::unpack and unpackUserType,
// then every typed getter for each element and a re-pack of the accepted tuple.
#include <cstddef>
#include <cstdint>
#include "fdb_client_init.h"
#include "fdbclient/Tuple.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbClientFuzzInit();
	return 0;
}

static void walk(const Tuple& t) {
	for (size_t i = 0; i < t.size(); i++) {
		try {
			switch (t.getType(i)) {
			case Tuple::INT:
				(void)t.getInt(i);
				break;
			case Tuple::BYTES:
			case Tuple::UTF8:
				(void)t.getString(i);
				break;
			case Tuple::BOOL:
				(void)t.getBool(i);
				break;
			case Tuple::FLOAT:
				(void)t.getFloat(i);
				break;
			case Tuple::DOUBLE:
				(void)t.getDouble(i);
				break;
			case Tuple::VERSIONSTAMP:
				(void)t.getVersionstamp(i);
				break;
			case Tuple::USER_TYPE:
				(void)t.getUserType(i);
				break;
			default:
				break;
			}
		} catch (Error&) {
		}
	}
	(void)t.pack();
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	StringRef in(data, size);
	try {
		walk(Tuple::unpack(in));
	} catch (Error&) {
	}
	try {
		walk(Tuple::unpackUserType(in));
	} catch (Error&) {
	}
	return 0;
}
