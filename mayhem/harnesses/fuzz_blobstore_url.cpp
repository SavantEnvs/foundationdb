// Fuzzes the blobstore:// URL parser (fdbclient/S3BlobStore.cpp, BlobStoreCommon.cpp):
// S3BlobStoreEndpoint::fromString, which parses credentials, host, port, resource and the
// query-string knobs of a backup/restore URL.
#include <cstddef>
#include <cstdint>
#include <string>
#include "fdb_client_init.h"
#include "fdbclient/S3BlobStore.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbClientFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	std::string url(reinterpret_cast<const char*>(data), size);
	std::string resource, error;
	S3BlobStoreEndpoint::ParametersT ignored;
	try {
		auto ep = S3BlobStoreEndpoint::fromString(url, {}, &resource, &error, &ignored);
		if (ep)
			(void)ep->getResourceURL(resource, "");
	} catch (Error&) {
	}
	return 0;
}
