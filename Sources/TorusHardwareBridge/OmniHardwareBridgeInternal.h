#ifndef OMNI_HARDWARE_BRIDGE_INTERNAL_H
#define OMNI_HARDWARE_BRIDGE_INTERNAL_H

#include "OmniHardwareBridge.h"
#ifdef __APPLE__
#include <IOKit/IOKitLib.h>
bool omni_smc_read_float_key(io_connect_t conn, const char *key, double *out_val);
#endif

#endif
