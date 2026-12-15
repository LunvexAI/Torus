#include "OmniHardwareBridgeInternal.h"
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <unistd.h>
#else
#ifndef IFF_UP
#define IFF_UP 0x1
#endif
#ifndef IFF_LOOPBACK
#define IFF_LOOPBACK 0x8
#endif
#ifndef IFF_RUNNING
#define IFF_RUNNING 0x40
#endif
#endif

bool omni_is_counted_physical_interface(const char *if_name, int32_t if_flags) {
    if (if_name == NULL || if_name[0] == '\0') {
        return false;
    }
    const int32_t required_mask = (IFF_UP | IFF_RUNNING);
    if ((if_flags & required_mask) != required_mask) {
        return false;
    }
    if ((if_flags & IFF_LOOPBACK) != 0) {
        return false;
    }
    if (strncmp(if_name, "en", 2) == 0 && if_name[2] >= '0' && if_name[2] <= '9') {
        return true;
    }
    if (strncmp(if_name, "pdp_ip", 6) == 0 && if_name[6] >= '0' && if_name[6] <= '9') {
        return true;
    }
    return false;
}

omni_net_counters64_t omni_parse_iflist2_buffer(const uint8_t *buf, size_t len) {
    omni_net_counters64_t result = {0, 0, 0, false};

#ifdef __APPLE__
    if (buf == NULL || len == 0) {
        return result;
    }

    const size_t min_rtm_header = offsetof(struct if_msghdr, ifm_type) + sizeof(((struct if_msghdr *)0)->ifm_type);
    const uint8_t *next = buf;
    const uint8_t *lim = buf + len;

    while (next < lim) {
        size_t remaining = (size_t)(lim - next);
        if (remaining < min_rtm_header) {
            break;
        }
        const struct if_msghdr *ifm = (const struct if_msghdr *)next;
        size_t msg_len = (size_t)ifm->ifm_msglen;
        if (msg_len < min_rtm_header || msg_len > remaining) {
            break;
        }
        next += msg_len;

        if (ifm->ifm_type == RTM_IFINFO2 &&
            msg_len >= sizeof(struct if_msghdr2) + offsetof(struct sockaddr_dl, sdl_data)) {
            const struct if_msghdr2 *ifm2 = (const struct if_msghdr2 *)ifm;
            const struct sockaddr_dl *sdl = (const struct sockaddr_dl *)(ifm2 + 1);
            size_t sdl_avail = msg_len - sizeof(struct if_msghdr2);
            size_t sdl_header = offsetof(struct sockaddr_dl, sdl_data);
            if (sdl_avail > sdl_header) {
                size_t max_nlen = sdl_avail - sdl_header;
                size_t name_len = (size_t)sdl->sdl_nlen;
                if (name_len > IFNAMSIZ) {
                    name_len = IFNAMSIZ;
                }
                if (name_len > max_nlen) {
                    name_len = max_nlen;
                }
                char if_name[IFNAMSIZ + 1];
                memcpy(if_name, sdl->sdl_data, name_len);
                if_name[name_len] = '\0';

                if (omni_is_counted_physical_interface(if_name, ifm2->ifm_flags)) {
                    result.total_ibytes += (uint64_t)ifm2->ifm_data.ifi_ibytes;
                    result.total_obytes += (uint64_t)ifm2->ifm_data.ifi_obytes;
                    result.active_physical_if_count += 1;
                }
            }
        }
    }

    result.success = true;
#else
    (void)buf;
    (void)len;
#endif
    return result;
}

omni_net_counters64_t omni_read_net_counters64(void) {
    omni_net_counters64_t result = {0, 0, 0, false};

#ifdef __APPLE__
    int mib[6] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t len = 0;
    if (sysctl(mib, 6, NULL, &len, NULL, 0) < 0 || len == 0) {
        return result;
    }

    uint8_t *buf = (uint8_t *)malloc(len);
    if (buf == NULL) {
        return result;
    }

    if (sysctl(mib, 6, buf, &len, NULL, 0) < 0) {
        free(buf);
        return result;
    }

    result = omni_parse_iflist2_buffer(buf, len);
    free(buf);
#endif
    return result;
}

uint32_t omni_smc_fourcc_to_uint32(const char *key) {
    if (key == NULL) {
        return 0;
    }
    return ((uint32_t)(uint8_t)key[0] << 24) |
           ((uint32_t)(uint8_t)key[1] << 16) |
           ((uint32_t)(uint8_t)key[2] << 8)  |
           ((uint32_t)(uint8_t)key[3]);
}

#ifdef __APPLE__
typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    uint16_t release;
} omni_smc_vers_t;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
} omni_smc_plimit_t;

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    char dataAttributes;
} omni_smc_keyinfo_t;

typedef struct {
    uint32_t key;
    omni_smc_vers_t vers;
    omni_smc_plimit_t pLimitData;
    omni_smc_keyinfo_t keyInfo;
    char result;
    char status;
    char data8;
    uint32_t data32;
    uint8_t bytes[32];
} omni_smc_keydata_t;

bool omni_smc_read_float_key(io_connect_t conn, const char *key, double *out_val) {
    omni_smc_keydata_t in_struct;
    omni_smc_keydata_t out_struct;
    size_t out_size = sizeof(omni_smc_keydata_t);

    memset(&in_struct, 0, sizeof(in_struct));
    memset(&out_struct, 0, sizeof(out_struct));
    in_struct.key = omni_smc_fourcc_to_uint32(key);
    in_struct.data8 = 9; // SMC_CMD_READ_KEYINFO

    if (IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size) != kIOReturnSuccess ||
        out_struct.result != 0 ||
        out_struct.keyInfo.dataSize == 0) {
        return false;
    }

    uint32_t data_type = out_struct.keyInfo.dataType;
    uint32_t data_size = out_struct.keyInfo.dataSize;
    in_struct.keyInfo.dataSize = data_size;
    in_struct.data8 = 5; // SMC_CMD_READ_BYTES
    memset(&out_struct, 0, sizeof(out_struct));

    if (IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size) != kIOReturnSuccess ||
        out_struct.result != 0) {
        return false;
    }

    // "flt " (IEEE 754 32-bit float，小端)
    if (data_size == 4 && data_type == omni_smc_fourcc_to_uint32("flt ")) {
        float fval = 0.0f;
        memcpy(&fval, out_struct.bytes, sizeof(float));
        if (!isfinite(fval)) {
            return false;
        }
        *out_val = (double)fval;
        return true;
    }
    // 16 位定点与无符号类型："sp78"(8.8 有符号)、"sp87"(9.7 有符号)、"fp88"(8.8 无符号)、"fpe2"(14.2 无符号)、"ui16"
    if (data_size >= 2) {
        uint16_t raw = ((uint16_t)out_struct.bytes[0] << 8) | (uint16_t)out_struct.bytes[1];
        if (data_type == omni_smc_fourcc_to_uint32("sp78")) {
            *out_val = (double)((int16_t)raw) / 256.0;
            return true;
        }
        if (data_type == omni_smc_fourcc_to_uint32("sp87")) {
            *out_val = (double)((int16_t)raw) / 128.0;
            return true;
        }
        if (data_type == omni_smc_fourcc_to_uint32("fp88")) {
            *out_val = (double)raw / 256.0;
            return true;
        }
        if (data_type == omni_smc_fourcc_to_uint32("fpe2")) {
            *out_val = (double)raw / 4.0;
            return true;
        }
        if (data_type == omni_smc_fourcc_to_uint32("ui16")) {
            *out_val = (double)raw;
            return true;
        }
    }
    if (data_size == 1 && data_type == omni_smc_fourcc_to_uint32("ui8 ")) {
        *out_val = (double)out_struct.bytes[0];
        return true;
    }
    return false;
}
#endif

omni_smc_power_flow_t omni_smc_read_power_flow(void) {
    omni_smc_power_flow_t flow = {0};
#ifdef __APPLE__
    io_service_t service = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) {
        return flow;
    }
    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess || conn == IO_OBJECT_NULL) {
        return flow;
    }

    double pdtr = 0.0, pstr = 0.0, pdbr = 0.0;
    bool has_pdtr = omni_smc_read_float_key(conn, "PDTR", &pdtr);
    bool has_pstr = omni_smc_read_float_key(conn, "PSTR", &pstr);
    bool has_pdbr = omni_smc_read_float_key(conn, "PDBR", &pdbr);
    static const char *voltage_keys[] = {"D1JV", "D2JV", "D3JV", "D4JV"};
    static const char *current_keys[] = {"D1JI", "D2JI", "D3JI", "D4JI"};
    for (int channel = 0; channel < 4; channel++) {
        double volts = 0.0, amps = 0.0;
        bool has_volts = omni_smc_read_float_key(conn, voltage_keys[channel], &volts);
        bool has_amps = omni_smc_read_float_key(conn, current_keys[channel], &amps);
        flow.has_port_rail[channel] = has_volts && has_amps;
        flow.port_volts[channel] = has_volts ? volts : 0.0;
        flow.port_amps[channel] = has_amps ? amps : 0.0;
    }

    IOServiceClose(conn);

    if (has_pdtr || has_pstr) {
        flow.adapter_input_watts = has_pdtr && pdtr > 0.0 ? pdtr : 0.0;
        flow.system_load_watts = has_pstr && pstr > 0.0 ? pstr : 0.0;
        flow.battery_charge_watts = flow.adapter_input_watts - flow.system_load_watts;
        flow.backlight_watts = (has_pdbr && pdbr >= 0.05) ? pdbr : 0.0;
        flow.supported = true;
    }
#endif
    return flow;
}

bool omni_smc_read_battery_temperature(double *out_celsius) {
    if (out_celsius == NULL) return false;
#ifdef __APPLE__
    io_service_t service = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) return false;
    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess || conn == IO_OBJECT_NULL) return false;

    // 电池包温度 key：Apple Silicon 上为 flt，Intel 上多为 sp78。
    static const char *keys[] = {"TB0T", "TB1T", "TB2T"};
    bool found = false;
    for (size_t i = 0; i < 3 && !found; i++) {
        double value = 0.0;
        if (omni_smc_read_float_key(conn, keys[i], &value) &&
            value > -20.0 && value < 80.0) {
            *out_celsius = value;
            found = true;
        }
    }
    IOServiceClose(conn);
    return found;
#else
    return false;
#endif
}

int32_t omni_smc_clamp_charge_limit_percent(int32_t percent) {
    if (percent < 50) return 50;
    if (percent > 100) return 100;
    return percent;
}

bool omni_smc_chte_is_inhibited(const uint8_t *bytes, uint32_t size) {
    if (bytes == NULL) return false;
    if (size != 1 && size != 4) return false;
    for (uint32_t i = 0; i < size; i++) {
        if (bytes[i] != 0) return true;
    }
    return false;
}

void omni_smc_chte_encode_payload(bool inhibit, uint32_t size, uint8_t *out_bytes) {
    if (out_bytes == NULL || size == 0) return;
    memset(out_bytes, 0, size);
    if (inhibit) {
        out_bytes[0] = 0x01;
    }
}

#ifdef __APPLE__
static bool omni_smc_read_key_raw(
    io_connect_t conn,
    const char *key,
    uint32_t *out_data_type,
    uint32_t *out_data_size,
    uint8_t out_bytes[32]
) {
    if (key == NULL || out_bytes == NULL) return false;
    omni_smc_keydata_t in_struct;
    omni_smc_keydata_t out_struct;
    size_t out_size = sizeof(omni_smc_keydata_t);

    memset(&in_struct, 0, sizeof(in_struct));
    memset(&out_struct, 0, sizeof(out_struct));
    in_struct.key = omni_smc_fourcc_to_uint32(key);
    in_struct.data8 = 9; // SMC_CMD_READ_KEYINFO

    if (IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size) != kIOReturnSuccess ||
        out_struct.result != 0 ||
        out_struct.keyInfo.dataSize == 0 ||
        out_struct.keyInfo.dataSize > 32) {
        return false;
    }

    uint32_t data_type = out_struct.keyInfo.dataType;
    uint32_t data_size = out_struct.keyInfo.dataSize;
    memset(&in_struct, 0, sizeof(in_struct));
    in_struct.key = omni_smc_fourcc_to_uint32(key);
    in_struct.keyInfo.dataSize = data_size;
    in_struct.data8 = 5; // SMC_CMD_READ_BYTES
    memset(&out_struct, 0, sizeof(out_struct));
    out_size = sizeof(omni_smc_keydata_t);

    if (IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size) != kIOReturnSuccess ||
        out_struct.result != 0) {
        return false;
    }

    if (out_data_type) *out_data_type = data_type;
    if (out_data_size) *out_data_size = data_size;
    memcpy(out_bytes, out_struct.bytes, 32);
    return true;
}

static bool omni_smc_write_key_bytes(
    io_connect_t conn,
    const char *key,
    const uint8_t *payload,
    uint32_t expected_size,
    bool verify_boolean_nonzero,
    char *out_error,
    size_t err_len
) {
    if (payload == NULL || expected_size < 1 || expected_size > 4) {
        if (out_error && err_len > 0) {
            snprintf(out_error, err_len, "SMC-ARG: invalid payload size %u for %s", expected_size, key ? key : "(null)");
        }
        return false;
    }

    omni_smc_keydata_t in_struct;
    omni_smc_keydata_t out_struct;
    size_t out_size = sizeof(omni_smc_keydata_t);

    memset(&in_struct, 0, sizeof(in_struct));
    memset(&out_struct, 0, sizeof(out_struct));
    in_struct.key = omni_smc_fourcc_to_uint32(key);
    in_struct.data8 = 9; // SMC_CMD_READ_KEYINFO

    kern_return_t kr = IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size);
    if (kr != kIOReturnSuccess || out_struct.result != 0 || out_struct.keyInfo.dataSize != expected_size) {
        if (out_error && err_len > 0) {
            snprintf(out_error, err_len, "SMC-KI: key %s info failed (kr=0x%x, res=%d, sz=%u)",
                     key, kr, (int)out_struct.result, out_struct.keyInfo.dataSize);
        }
        return false;
    }

    memset(&in_struct, 0, sizeof(in_struct));
    memset(&out_struct, 0, sizeof(out_struct));
    in_struct.key = omni_smc_fourcc_to_uint32(key);
    in_struct.data8 = 6; // SMC_CMD_WRITE_BYTES
    in_struct.keyInfo.dataSize = expected_size;
    memcpy(in_struct.bytes, payload, expected_size);
    out_size = sizeof(omni_smc_keydata_t);

    kr = IOConnectCallStructMethod(conn, 2, &in_struct, sizeof(in_struct), &out_struct, &out_size);
    if (kr != kIOReturnSuccess || out_struct.result != 0) {
        if (out_error && err_len > 0) {
            snprintf(out_error, err_len, "SMC-WR: write %s failed (kr=0x%x, res=%d)",
                     key, kr, (int)out_struct.result);
        }
        return false;
    }

    uint32_t rb_size = 0;
    uint8_t rb_bytes[32] = {0};
    if (!omni_smc_read_key_raw(conn, key, NULL, &rb_size, rb_bytes) || rb_size < expected_size) {
        if (out_error && err_len > 0) {
            snprintf(out_error, err_len, "SMC-RB: readback %s failed", key);
        }
        return false;
    }

    bool rb_ok = false;
    if (verify_boolean_nonzero) {
        bool want_nonzero = false;
        bool got_nonzero = false;
        for (uint32_t i = 0; i < expected_size; i++) {
            if (payload[i] != 0) want_nonzero = true;
            if (rb_bytes[i] != 0) got_nonzero = true;
        }
        rb_ok = (got_nonzero == want_nonzero);
    } else {
        rb_ok = (memcmp(rb_bytes, payload, expected_size) == 0);
    }
    if (!rb_ok) {
        if (out_error && err_len > 0) {
            snprintf(out_error, err_len, "SMC-RB: %s mismatch (wrote 0x%02x, read 0x%02x)",
                     key, (unsigned)payload[0], (unsigned)rb_bytes[0]);
        }
        return false;
    }
    return true;
}

static bool omni_smc_write_key_byte(
    io_connect_t conn,
    const char *key,
    uint8_t byte_val,
    bool verify_boolean_nonzero,
    char *out_error,
    size_t err_len
) {
    return omni_smc_write_key_bytes(conn, key, &byte_val, 1, verify_boolean_nonzero, out_error, err_len);
}
#endif

omni_smc_charge_limit_status_t omni_smc_read_charge_limit(void) {
    omni_smc_charge_limit_status_t status;
    memset(&status, 0, sizeof(status));
    status.hardware_limit_percent = -1;
#ifdef __APPLE__
    io_service_t service = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) {
        return status;
    }
    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess || conn == IO_OBJECT_NULL) {
        return status;
    }

    uint32_t sz = 0;
    uint8_t bytes[32] = {0};
    if (omni_smc_read_key_raw(conn, "CHTE", NULL, &sz, bytes) && (sz == 4 || sz == 1)) {
        status.supported = true;
        status.charging_inhibited = omni_smc_chte_is_inhibited(bytes, sz);
        status.hardware_limit_percent = -1;
        snprintf(status.backend_key, sizeof(status.backend_key), "%s", "CHTE");
        IOServiceClose(conn);
        return status;
    }

    static const char *apple_silicon_keys[] = {"CH0B", "CH0C"};
    for (size_t i = 0; i < 2; i++) {
        if (omni_smc_read_key_raw(conn, apple_silicon_keys[i], NULL, &sz, bytes) && sz == 1) {
            status.supported = true;
            status.charging_inhibited = (bytes[0] != 0);
            status.hardware_limit_percent = -1;
            snprintf(status.backend_key, sizeof(status.backend_key), "%s", apple_silicon_keys[i]);
            IOServiceClose(conn);
            return status;
        }
    }

    if (omni_smc_read_key_raw(conn, "BCLM", NULL, &sz, bytes) && sz == 1) {
        int32_t pct = (int32_t)bytes[0];
        if (pct >= 0 && pct <= 100) {
            status.supported = true;
            status.hardware_limit_percent = pct;
            status.charging_inhibited = (pct < 100);
            snprintf(status.backend_key, sizeof(status.backend_key), "%s", "BCLM");
        }
    }
    IOServiceClose(conn);
#endif
    return status;
}

bool omni_smc_write_charge_control(
    bool inhibit_charging,
    int32_t bclm_percent,
    char *out_backend_key,
    size_t key_len,
    char *out_error,
    size_t err_len
) {
    if (out_backend_key && key_len > 0) out_backend_key[0] = '\0';
    if (out_error && err_len > 0) out_error[0] = '\0';
#ifdef __APPLE__
    io_service_t service = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (service == IO_OBJECT_NULL) {
        if (out_error && err_len > 0) snprintf(out_error, err_len, "SMC-UNSUPPORTED: AppleSMC service unavailable");
        return false;
    }
    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess || conn == IO_OBJECT_NULL) {
        if (out_error && err_len > 0) snprintf(out_error, err_len, "SMC-OPEN: IOServiceOpen failed (0x%x)", kr);
        return false;
    }

    uint32_t sz = 0;
    uint8_t bytes[32] = {0};
    if (omni_smc_read_key_raw(conn, "CHTE", NULL, &sz, bytes) && (sz == 4 || sz == 1)) {
        if (out_backend_key && key_len > 0) {
            snprintf(out_backend_key, key_len, "%s", "CHTE");
        }
        uint8_t payload[4] = {0, 0, 0, 0};
        omni_smc_chte_encode_payload(inhibit_charging, sz, payload);
        bool ok = omni_smc_write_key_bytes(conn, "CHTE", payload, sz, true, out_error, err_len);
        IOServiceClose(conn);
        return ok;
    }

    static const char *apple_silicon_keys[] = {"CH0B", "CH0C"};
    for (size_t i = 0; i < 2; i++) {
        const char *k = apple_silicon_keys[i];
        if (omni_smc_read_key_raw(conn, k, NULL, &sz, bytes) && sz == 1) {
            if (out_backend_key && key_len > 0) {
                snprintf(out_backend_key, key_len, "%s", k);
            }
            uint8_t target = inhibit_charging ? 0x02 : 0x00;
            bool ok = omni_smc_write_key_byte(conn, k, target, true, out_error, err_len);
            IOServiceClose(conn);
            return ok;
        }
    }

    if (omni_smc_read_key_raw(conn, "BCLM", NULL, &sz, bytes) && sz == 1) {
        if (out_backend_key && key_len > 0) {
            snprintf(out_backend_key, key_len, "%s", "BCLM");
        }
        int32_t target_pct = inhibit_charging ? omni_smc_clamp_charge_limit_percent(bclm_percent) : 100;
        bool ok = omni_smc_write_key_byte(conn, "BCLM", (uint8_t)target_pct, false, out_error, err_len);
        IOServiceClose(conn);
        return ok;
    }

    IOServiceClose(conn);
    if (out_error && err_len > 0) {
        snprintf(out_error, err_len, "SMC-NOKEY: CHTE/CH0B/CH0C/BCLM not present on this Mac");
    }
    return false;
#else
    (void)inhibit_charging;
    (void)bclm_percent;
    if (out_error && err_len > 0) snprintf(out_error, err_len, "SMC-UNSUPPORTED: non-Apple platform");
    return false;
#endif
}

