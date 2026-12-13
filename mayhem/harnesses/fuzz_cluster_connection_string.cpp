// Fuzzes the cluster file / connection string parser (fdbclient/MonitorLeader.cpp):
// ClusterConnectionString(std::string), which splits "desc:id@addr,addr" and parses each
// coordinator as a NetworkAddress or Hostname, then re-serializes it with toString().
#include <cstddef>
#include <cstdint>
#include <string>
#include "fdb_client_init.h"
#include "fdbclient/CoordinationInterface.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbClientFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	try {
		ClusterConnectionString cs(std::string(reinterpret_cast<const char*>(data), size));
		(void)cs.toString();
	} catch (Error&) {
	}
	return 0;
}
