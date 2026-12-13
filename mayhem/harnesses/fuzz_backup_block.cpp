// Fuzzes the backup file block decoders (fdbclient/BackupFileFormat.cpp): range-file blocks and
// mutation-log blocks, as read back from a backup container / blob store during restore.
// Each decoder checks its own version header, so the same buffer is given to both.
#include <cstddef>
#include <cstdint>
#include "fdb_client_init.h"
#include "fdbclient/BackupFileFormat.h"

extern "C" int LLVMFuzzerInitialize(int*, char***) {
	fdbClientFuzzInit();
	return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
	Standalone<StringRef> buf(StringRef(data, size));
	try {
		(void)fileBackup::decodeRangeFileBlock(buf);
	} catch (Error&) {
	}
	try {
		(void)fileBackup::decodeMutationLogFileBlock(buf);
	} catch (Error&) {
	}
	return 0;
}
