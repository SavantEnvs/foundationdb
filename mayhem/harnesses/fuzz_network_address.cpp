// Fuzzes the address parsers that read cluster files and --public-address/--listen-address values
// (flow/network.cpp: NetworkAddress::parse, parseList, IPAddress::parse).
#include <cstddef>
#include <cstdint>
#include <string>
#include "fdb_fuzz_init.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	std::string input(reinterpret_cast<const char*>(data), size);
	try {
		(void)NetworkAddress::parse(input).toString();
	} catch (Error&) {
	}
	try {
		for (auto const& a : NetworkAddress::parseList(input))
			(void)a.toString();
	} catch (Error&) {
	}
	auto ip = IPAddress::parse(input);
	if (ip.present())
		(void)ip.get().toString();
	return 0;
}
