// Fuzzes the --tls-verify-peers rule language parser (flow/TLSConfig.cpp, TLSPolicy::Rule),
// the parser TLSPolicy::set_verify_peers runs on each configured rule string.
#include <cstddef>
#include <cstdint>
#include <stdexcept>
#include <string>
#include "fdb_fuzz_init.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	std::string input(reinterpret_cast<const char*>(data), size);
	try {
		TLSPolicy::Rule rule(input);
		(void)rule.toString();
	} catch (Error&) {
		// tls_error / invalid option: documented rejection of a malformed rule
	} catch (std::runtime_error&) {
		// Rule() rejects malformed criteria with std::runtime_error ("parse_verify", "splitPair", ...)
	}
	return 0;
}
