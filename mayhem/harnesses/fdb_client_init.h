// One-time setup for the fdbclient harnesses: same as fdb_fuzz_init.h, but fdbclient/Knobs.h already
// declares the Randomize/IsSimulated boolean params, and client knobs are initialised too (as
// fdbclient/fdbclient_test.cpp does). Nothing here is changed by any input.
#pragma once
#include "flow/Knobs.h"
#include "flow/TLSConfig.h"
#include "flow/network.h"
#include "fdbclient/Knobs.h"

static inline void fdbClientFuzzInit() {
	static bool done = false;
	if (done)
		return;
	done = true;
	resetFlowKnobs(Randomize::False, IsSimulated::False);
	initializeClientKnobs(Randomize::False, IsSimulated::False);
	g_network = newNet2(TLSConfig());
}
