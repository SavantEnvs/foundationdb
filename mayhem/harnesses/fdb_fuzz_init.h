// Shared one-time setup for the FoundationDB fuzz harnesses.
// Flow code (TraceEvent, Error, knobs) expects FLOW_KNOBS and g_network to exist, as in
// fdbrpc/fdbrpc_test.cpp's initializeNetwork(). The network is created once and never run; no
// harness changes it, so every input sees the same read-only state.
#pragma once
#include "flow/Knobs.h"
#include "flow/TLSConfig.h"
#include "flow/network.h"
#include "flow/BooleanParam.h"

FDB_BOOLEAN_PARAM(IsSimulated);
FDB_BOOLEAN_PARAM(Randomize);

static inline void fdbFuzzInit() {
	static bool done = false;
	if (done)
		return;
	done = true;
	resetFlowKnobs(Randomize::False, IsSimulated::False);
	g_network = newNet2(TLSConfig());
}
