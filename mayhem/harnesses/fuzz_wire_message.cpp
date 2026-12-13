// Fuzzes deserialization of peer wire messages as FlowTransport does it (fdbrpc/FlowTransport.cpp:1381):
// ArenaObjectReader over the packet body with AssumeVersion(currentProtocolVersion()). The first byte
// picks the message type: LeaderInfo (coordinator replies; a forwarded one carries a
// ClusterConnectionString) or CommitTransactionRequest (client -> commit proxy).
#include <cstddef>
#include <cstdint>
#include "fdb_client_init.h"
#include "fdbclient/CoordinationInterface.h"
#include "fdbclient/CommitProxyInterface.h"
#include "fdbrpc/FlowTransport.h"
#include "flow/ObjectSerializer.h"
#include "flow/ProtocolVersion.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbClientFuzzInit();
	// Endpoint/token deserialization consults the transport, as in fdbrpc_test's initializeNetwork().
	FlowTransport::createInstance(true, 1, WLTOKEN_FIRST_AVAILABLE);
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	if (size < 1)
		return -1;
	StringRef body(data + 1, size - 1);
	try {
		ArenaObjectReader reader(Arena(), body, AssumeVersion(currentProtocolVersion()));
		if (data[0] & 1) {
			CommitTransactionRequest req;
			reader.deserialize(req);
			(void)req.transaction.mutations.size();
		} else {
			LeaderInfo li;
			reader.deserialize(li);
			if (li.forward)
				(void)ClusterConnectionString(li.serializedInfo.toString()).toString();
		}
	} catch (Error&) {
	}
	return 0;
}
