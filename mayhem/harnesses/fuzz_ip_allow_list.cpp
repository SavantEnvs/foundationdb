// Fuzzes the trusted-subnet parser behind `fdbserver --trusted-subnet-<name> <cidr>`:
// IPAllowList::addTrustedSubnet -> AuthAllowedSubnet::fromString (fdbrpc/IPAllowList.cpp), then
// evaluates the resulting allow list. Each input line is one --trusted-subnet value.
#include <cstddef>
#include <cstdint>
#include <stdexcept>
#include <string>
#include <string_view>
#include <boost/system/system_error.hpp>
#include "fdb_fuzz_init.h"
#include "fdbrpc/IPAllowList.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	std::string input(reinterpret_cast<const char*>(data), size);
	IPAllowList list;
	size_t start = 0;
	while (start <= input.size()) {
		size_t nl = input.find('\n', start);
		if (nl == std::string::npos)
			nl = input.size();
		std::string_view line(input.data() + start, nl - start);
		try {
			list.addTrustedSubnet(line);
		} catch (Error&) {
			// invalid_option: documented rejection of a malformed subnet
		} catch (boost::system::system_error&) {
			// boost::asio::ip::make_address rejects a malformed address by throwing
		} catch (std::invalid_argument&) {
		} catch (std::out_of_range&) {
		}
		start = nl + 1;
	}
	for (auto const& subnet : list.subnets()) {
		(void)subnet.netmaskWeight();
		(void)subnet.netmask().toString();
	}
	(void)list(IPAddress(0x7f000001u));
	std::array<unsigned char, 16> v6{};
	v6[15] = 1;
	(void)list(IPAddress(v6));
	return 0;
}
