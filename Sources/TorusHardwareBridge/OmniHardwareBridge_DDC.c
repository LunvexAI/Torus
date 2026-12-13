#include "OmniHardwareBridge.h"
#include <string.h>
#include <stdlib.h>

#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <unistd.h>
#include <dlfcn.h>
#include <dispatch/dispatch.h>

typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreate(CFAllocatorRef allocator) __attribute__((weak_import));
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service) __attribute__((weak_import));
extern IOReturn IOAVServiceWriteI2C(
    IOAVServiceRef service,
    uint32_t chipAddress,
    uint32_t dataAddress,
    void *inputBuffer,
    uint32_t inputBufferSize
) __attribute__((weak_import));
extern IOReturn IOAVServiceReadI2C(
    IOAVServiceRef service,
    uint32_t chipAddress,
    uint32_t dataAddress,
    void *outputBuffer,
    uint32_t outputBufferSize
) __attribute__((weak_import));

typedef int (*omni_ds_set_brightness_fn)(uint32_t, float);
typedef int (*omni_ds_get_brightness_fn)(uint32_t, float *);

static omni_ds_set_brightness_fn g_ds_set_brightness = NULL;
static omni_ds_get_brightness_fn g_ds_get_brightness = NULL;

static void omni_load_display_services_once(void *ctx) {
    (void)ctx;
    void *handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    if (handle != NULL) {
        g_ds_set_brightness = (omni_ds_set_brightness_fn)dlsym(handle, "DisplayServicesSetBrightness");
        g_ds_get_brightness = (omni_ds_get_brightness_fn)dlsym(handle, "DisplayServicesGetBrightness");
    }
}

static void omni_ensure_display_services_loaded(void) {
    static dispatch_once_t once_token;
    dispatch_once_f(&once_token, NULL, omni_load_display_services_once);
}
#endif

void omni_ddc_build_set_vcp_packet(uint8_t vcp_code, uint16_t value, uint8_t *out_packet) {
    if (out_packet == NULL) {
        return;
    }
    out_packet[0] = 0x51;
    out_packet[1] = 0x84;
    out_packet[2] = 0x03;
    out_packet[3] = vcp_code;
    out_packet[4] = (uint8_t)((value >> 8) & 0xFF);
    out_packet[5] = (uint8_t)(value & 0xFF);

    uint8_t checksum = 0x6E;
    for (int i = 0; i < 6; ++i) {
        checksum ^= out_packet[i];
    }
    out_packet[6] = checksum;
}

void omni_ddc_build_get_vcp_packet(uint8_t vcp_code, uint8_t *out_packet) {
    if (out_packet == NULL) {
        return;
    }
    out_packet[0] = 0x51;   // 目标地址（display）
    out_packet[1] = 0x82;   // 长度（含 0x80 标志位）
    out_packet[2] = 0x01;   // Get VCP Feature & VCP Feature opcode
    out_packet[3] = vcp_code;
    uint8_t checksum = 0x6E;
    for (int i = 0; i < 4; ++i) {
        checksum ^= out_packet[i];
    }
    out_packet[4] = checksum;
}

bool omni_ddc_parse_reply_packet(
    const uint8_t *packet,
    size_t length,
    uint8_t expected_vcp,
    uint16_t *out_current,
    uint16_t *out_max
) {
    if (packet == NULL || length < 11 || out_current == NULL || out_max == NULL) {
        return false;
    }
    if (packet[2] != 0x02 || packet[3] != 0x00 || packet[4] != expected_vcp) {
        return false;
    }
    uint8_t checksum = 0x50;
    for (size_t i = 0; i < 10; ++i) {
        checksum ^= packet[i];
    }
    if (checksum != packet[10]) {
        return false;
    }
    *out_max = (uint16_t)(((uint16_t)packet[6] << 8) | packet[7]);
    *out_current = (uint16_t)(((uint16_t)packet[8] << 8) | packet[9]);
    return true;
}

bool omni_ddc_display_identity_matches(
    uint32_t target_vendor,
    uint32_t target_model,
    uint32_t target_serial,
    uint32_t cand_vendor,
    uint32_t cand_model,
    uint32_t cand_serial
) {
    if (target_vendor == 0 || target_model == 0) {
        return false;
    }
    if (cand_vendor != target_vendor || cand_model != target_model) {
        return false;
    }
    if (target_serial != 0 && cand_serial != 0 && cand_serial != target_serial) {
        return false;
    }
    return true;
}

#ifdef __APPLE__
static bool omni_cfdict_read_uint32(CFDictionaryRef dict, CFStringRef key, uint32_t *out_val) {
    if (dict == NULL || key == NULL || out_val == NULL) {
        return false;
    }
    CFTypeRef val = CFDictionaryGetValue(dict, key);
    if (val == NULL || CFGetTypeID(val) != CFNumberGetTypeID()) {
        return false;
    }
    int64_t tmp = 0;
    if (!CFNumberGetValue((CFNumberRef)val, kCFNumberSInt64Type, &tmp) || tmp < 0) {
        return false;
    }
    *out_val = (uint32_t)tmp;
    return true;
}

static bool omni_ioreg_read_uint32(io_registry_entry_t entry, CFStringRef key, uint32_t *out_val) {
    CFTypeRef prop = IORegistryEntryCreateCFProperty(entry, key, kCFAllocatorDefault, 0);
    if (prop == NULL) {
        return false;
    }
    bool ok = false;
    if (CFGetTypeID(prop) == CFNumberGetTypeID()) {
        int64_t tmp = 0;
        if (CFNumberGetValue((CFNumberRef)prop, kCFNumberSInt64Type, &tmp) && tmp >= 0) {
            *out_val = (uint32_t)tmp;
            ok = true;
        }
    }
    CFRelease(prop);
    return ok;
}

static bool omni_entry_is_embedded_location(io_registry_entry_t entry) {
    CFTypeRef locRef = IORegistryEntryCreateCFProperty(entry, CFSTR("Location"), kCFAllocatorDefault, 0);
    if (locRef == NULL) {
        return false;
    }
    bool embedded = false;
    if (CFGetTypeID(locRef) == CFStringGetTypeID()) {
        embedded = (CFStringCompare((CFStringRef)locRef, CFSTR("Embedded"), 0) == kCFCompareEqualTo);
    }
    CFRelease(locRef);
    return embedded;
}

/// 从当前节点（或包含 DisplayAttributes 的祖先节点）提取 ProductAttributes 里的身份与可选名称。
static bool omni_extract_display_attributes(
    io_registry_entry_t entry,
    uint32_t *out_vendor,
    uint32_t *out_model,
    uint32_t *out_serial,
    char *out_name,
    size_t out_name_size
) {
    CFTypeRef attrsRef = IORegistryEntryCreateCFProperty(entry, CFSTR("DisplayAttributes"), kCFAllocatorDefault, 0);
    if (attrsRef != NULL) {
        bool matched_attrs = false;
        if (CFGetTypeID(attrsRef) == CFDictionaryGetTypeID()) {
            CFTypeRef prodRef = CFDictionaryGetValue((CFDictionaryRef)attrsRef, CFSTR("ProductAttributes"));
            if (prodRef != NULL && CFGetTypeID(prodRef) == CFDictionaryGetTypeID()) {
                CFDictionaryRef prod = (CFDictionaryRef)prodRef;
                uint32_t v = 0, m = 0, s = 0;
                bool has_v = omni_cfdict_read_uint32(prod, CFSTR("LegacyManufacturerID"), &v);
                bool has_m = omni_cfdict_read_uint32(prod, CFSTR("ProductID"), &m);
                (void)omni_cfdict_read_uint32(prod, CFSTR("SerialNumber"), &s);
                if (has_v && has_m) {
                    if (out_vendor != NULL) *out_vendor = v;
                    if (out_model != NULL) *out_model = m;
                    if (out_serial != NULL) *out_serial = s;
                    matched_attrs = true;
                    if (out_name != NULL && out_name_size > 0) {
                        out_name[0] = '\0';
                        CFTypeRef nameRef = CFDictionaryGetValue(prod, CFSTR("ProductName"));
                        if (nameRef != NULL && CFGetTypeID(nameRef) == CFStringGetTypeID()) {
                            (void)CFStringGetCString((CFStringRef)nameRef, out_name, (CFIndex)out_name_size, kCFStringEncodingUTF8);
                        }
                    }
                }
            }
        }
        CFRelease(attrsRef);
        if (matched_attrs) {
            return true;
        }
    }

    // Intel / 通用 IODisplayConnect 属性回退
    uint32_t v = 0, m = 0, s = 0;
    if (omni_ioreg_read_uint32(entry, CFSTR("DisplayVendorID"), &v) &&
        omni_ioreg_read_uint32(entry, CFSTR("DisplayProductID"), &m)) {
        (void)omni_ioreg_read_uint32(entry, CFSTR("DisplaySerialNumber"), &s);
        if (out_vendor != NULL) *out_vendor = v;
        if (out_model != NULL) *out_model = m;
        if (out_serial != NULL) *out_serial = s;
        if (out_name != NULL && out_name_size > 0) {
            out_name[0] = '\0';
            CFTypeRef namesRef = IORegistryEntryCreateCFProperty(entry, CFSTR("DisplayProductName"), kCFAllocatorDefault, 0);
            if (namesRef != NULL) {
                if (CFGetTypeID(namesRef) == CFDictionaryGetTypeID()) {
                    CFDictionaryRef dict = (CFDictionaryRef)namesRef;
                    CFIndex count = CFDictionaryGetCount(dict);
                    if (count > 0) {
                        const void *firstVal = NULL;
                        CFDictionaryGetKeysAndValues(dict, NULL, &firstVal);
                        if (firstVal != NULL && CFGetTypeID(firstVal) == CFStringGetTypeID()) {
                            (void)CFStringGetCString((CFStringRef)firstVal, out_name, (CFIndex)out_name_size, kCFStringEncodingUTF8);
                        }
                    }
                } else if (CFGetTypeID(namesRef) == CFStringGetTypeID()) {
                    (void)CFStringGetCString((CFStringRef)namesRef, out_name, (CFIndex)out_name_size, kCFStringEncodingUTF8);
                }
                CFRelease(namesRef);
            }
        }
        return true;
    }
    return false;
}

static bool omni_read_ancestor_display_identity(
    io_service_t service,
    uint32_t *out_vendor,
    uint32_t *out_model,
    uint32_t *out_serial,
    char *out_name,
    size_t out_name_size
) {
    io_registry_entry_t current = service;
    IOObjectRetain(current);
    for (int depth = 0; depth < 8; ++depth) {
        if (omni_extract_display_attributes(current, out_vendor, out_model, out_serial, out_name, out_name_size)) {
            IOObjectRelease(current);
            return true;
        }
        io_registry_entry_t parent = IO_OBJECT_NULL;
        if (IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) != KERN_SUCCESS || parent == IO_OBJECT_NULL) {
            break;
        }
        IOObjectRelease(current);
        current = parent;
    }
    IOObjectRelease(current);
    return false;
}

/// 精准匹配与 target (vendor/model/serial) 归属一致的 DCPAVServiceProxy。
/// 仅当只有 1 台外接显示器且仅有 1 个非内置 DCPAVServiceProxy 时才允许单屏回退；
/// 多屏未命中明确身份时返回 NULL，避免错发或群发。
static IOAVServiceRef omni_copy_matching_av_service(
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    uint32_t external_count
) {
    if (IOAVServiceCreateWithService == NULL) {
        return NULL;
    }
    io_iterator_t iter = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching("DCPAVServiceProxy"), &iter) != kIOReturnSuccess) {
        return NULL;
    }

    IOAVServiceRef matched = NULL;
    io_service_t single_non_embedded = IO_OBJECT_NULL;
    uint32_t non_embedded_count = 0;

    io_service_t service = IO_OBJECT_NULL;
    while ((service = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
        if (omni_entry_is_embedded_location(service)) {
            IOObjectRelease(service);
            continue;
        }
        non_embedded_count += 1;

        uint32_t cand_v = 0, cand_m = 0, cand_s = 0;
        if (omni_read_ancestor_display_identity(service, &cand_v, &cand_m, &cand_s, NULL, 0) &&
            omni_ddc_display_identity_matches(vendor, model, serial, cand_v, cand_m, cand_s)) {
            matched = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
            IOObjectRelease(service);
            break;
        }

        if (non_embedded_count == 1) {
            single_non_embedded = service; // retain transferred to single_non_embedded
        } else {
            IOObjectRelease(service);
        }
    }
    IOObjectRelease(iter);

    if (matched != NULL) {
        if (single_non_embedded != IO_OBJECT_NULL) {
            IOObjectRelease(single_non_embedded);
        }
        return matched;
    }

    if (external_count == 1 && non_embedded_count == 1 && single_non_embedded != IO_OBJECT_NULL) {
        matched = IOAVServiceCreateWithService(kCFAllocatorDefault, single_non_embedded);
    }
    if (single_non_embedded != IO_OBJECT_NULL) {
        IOObjectRelease(single_non_embedded);
    }
    return matched;
}
#endif

bool omni_ddc_read_display_name(
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    char *out_buf,
    size_t buf_size
) {
    if (out_buf == NULL || buf_size == 0 || vendor == 0 || model == 0) {
        return false;
    }
    out_buf[0] = '\0';
#ifdef __APPLE__
    static const char *classes[] = {"IOMobileFramebuffer", "DCPAVServiceProxy", "IODisplayConnect"};
    for (size_t c = 0; c < 3; ++c) {
        io_iterator_t iter = IO_OBJECT_NULL;
        if (IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching(classes[c]), &iter) != kIOReturnSuccess) {
            continue;
        }
        io_service_t service = IO_OBJECT_NULL;
        bool found = false;
        while ((service = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            uint32_t cand_v = 0, cand_m = 0, cand_s = 0;
            char name_buf[128] = {0};
            bool ok = (c == 1)
                ? omni_read_ancestor_display_identity(service, &cand_v, &cand_m, &cand_s, name_buf, sizeof(name_buf))
                : omni_extract_display_attributes(service, &cand_v, &cand_m, &cand_s, name_buf, sizeof(name_buf));
            IOObjectRelease(service);
            if (ok &&
                name_buf[0] != '\0' &&
                omni_ddc_display_identity_matches(vendor, model, serial, cand_v, cand_m, cand_s)) {
                snprintf(out_buf, buf_size, "%s", name_buf);
                found = true;
                break;
            }
        }
        IOObjectRelease(iter);
        if (found) {
            return true;
        }
    }
    return false;
#else
    (void)serial;
    return false;
#endif
}

bool omni_ddc_send_vcp_command_for_display(
    uint32_t display_id,
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    uint32_t external_count,
    uint8_t vcp_code,
    uint16_t value
) {
    uint8_t packet[7] = {0};
    omni_ddc_build_set_vcp_packet(vcp_code, value, packet);
#ifdef __APPLE__
    // 1. 亮度控制 (0x10) 优先走 DisplayServices（按 display_id 原生精确路由）
    if (vcp_code == OMNI_DDC_VCP_BRIGHTNESS) {
        omni_ensure_display_services_loaded();
        if (g_ds_set_brightness != NULL) {
            float norm = (float)value / 100.0f;
            if (norm < 0.0f) norm = 0.0f;
            if (norm > 1.0f) norm = 1.0f;
            if (g_ds_set_brightness(display_id, norm) == 0) {
                return true;
            }
        }
    }

    // 2. Apple Silicon：精准匹配归属该 display 的 DCPAVServiceProxy 发送 DDC/CI I2C 报文
    if (IOAVServiceWriteI2C == NULL) {
        return false;
    }

    bool sent = false;
    IOAVServiceRef avService = omni_copy_matching_av_service(vendor, model, serial, external_count);
    if (avService != NULL) {
        if (IOAVServiceWriteI2C(avService, 0x37, 0x51, &packet[1], 6) == kIOReturnSuccess) {
            sent = true;
        }
        CFRelease(avService);
        return sent;
    }

    // 3. 仅当非多屏歧义环境时，才允许尝试通用 IOAVServiceCreate 回退
    if (external_count <= 1 && IOAVServiceCreate != NULL) {
        IOAVServiceRef fallback = IOAVServiceCreate(kCFAllocatorDefault);
        if (fallback != NULL) {
            if (IOAVServiceWriteI2C(fallback, 0x37, 0x51, &packet[1], 6) == kIOReturnSuccess) {
                sent = true;
            }
            CFRelease(fallback);
        }
    }
    return sent;
#else
    (void)display_id;
    (void)vendor;
    (void)model;
    (void)serial;
    (void)external_count;
    return false;
#endif
}

bool omni_ddc_read_vcp_value_for_display(
    uint32_t display_id,
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    uint32_t external_count,
    uint8_t vcp_code,
    uint16_t *out_current,
    uint16_t *out_max
) {
    if (out_current == NULL || out_max == NULL) {
        return false;
    }
#ifdef __APPLE__
    // 1. 亮度优先使用 DisplayServices 只读接口（按 display_id 精确路由）
    if (vcp_code == OMNI_DDC_VCP_BRIGHTNESS) {
        omni_ensure_display_services_loaded();
        if (g_ds_get_brightness != NULL) {
            float norm = -1.0f;
            if (g_ds_get_brightness(display_id, &norm) == 0 && norm >= 0.0f && norm <= 1.0f) {
                *out_current = (uint16_t)(norm * 100.0f + 0.5f);
                *out_max = 100;
                return true;
            }
        }
    }

    // 2. 通用 DDC/CI Get VCP：写请求帧 -> 读回帧 -> 校验和 + VCP code 双重校验。
    if (IOAVServiceReadI2C == NULL || IOAVServiceWriteI2C == NULL) {
        return false;
    }

    uint8_t request[5] = {0};
    omni_ddc_build_get_vcp_packet(vcp_code, request);
    uint8_t reply[12] = {0};

    IOAVServiceRef avService = omni_copy_matching_av_service(vendor, model, serial, external_count);
    if (avService == NULL && external_count <= 1 && IOAVServiceCreate != NULL) {
        avService = IOAVServiceCreate(kCFAllocatorDefault);
    }
    if (avService == NULL) {
        return false;
    }

    bool parsed = false;
    if (IOAVServiceWriteI2C(avService, 0x37, 0x51, &request[1], 4) == kIOReturnSuccess &&
        IOAVServiceReadI2C(avService, 0x37, 0x51, reply, (uint32_t)sizeof(reply)) == kIOReturnSuccess) {
        uint16_t current = 0, maximum = 0;
        if (omni_ddc_parse_reply_packet(reply, 11, vcp_code, &current, &maximum) ||
            omni_ddc_parse_reply_packet(reply + 1, 11, vcp_code, &current, &maximum)) {
            if (maximum > 0) {
                *out_current = current;
                *out_max = maximum;
                parsed = true;
            }
        }
    }
    CFRelease(avService);
    return parsed;
#else
    (void)display_id;
    (void)vendor;
    (void)model;
    (void)serial;
    (void)external_count;
    return false;
#endif
}

bool omni_ddc_send_vcp_command(uint32_t display_id, uint8_t vcp_code, uint16_t value) {
    return omni_ddc_send_vcp_command_for_display(display_id, 0, 0, 0, 1, vcp_code, value);
}

bool omni_ddc_read_vcp_value(
    uint32_t display_id,
    uint8_t vcp_code,
    uint16_t *out_current,
    uint16_t *out_max
) {
    return omni_ddc_read_vcp_value_for_display(display_id, 0, 0, 0, 1, vcp_code, out_current, out_max);
}

