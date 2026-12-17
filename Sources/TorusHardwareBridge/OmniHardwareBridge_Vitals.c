#include "OmniHardwareBridgeInternal.h"
#include <string.h>
#include <stdlib.h>

#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <sys/types.h>
#include <sys/sysctl.h>
#include <sys/param.h>
#include <sys/mount.h>
#include <mach/mach.h>
#include <mach/mach_host.h>
#include <mach/vm_map.h>
#include <unistd.h>
#include <dlfcn.h>
#include <dispatch/dispatch.h>
#include <pthread.h>
#endif

// MARK: - 设备性能遥测（Mach / sysctl / AppleSMC / IOHID / IOReport）

#ifdef __APPLE__
typedef CFTypeRef (*omni_hid_client_create_fn)(CFAllocatorRef);
typedef void (*omni_hid_set_matching_fn)(CFTypeRef, CFDictionaryRef);
typedef CFArrayRef (*omni_hid_copy_services_fn)(CFTypeRef);
typedef CFTypeRef (*omni_hid_service_copy_prop_fn)(CFTypeRef, CFStringRef);
typedef CFTypeRef (*omni_hid_service_copy_event_fn)(CFTypeRef, int64_t, CFTypeRef, int32_t);
typedef double (*omni_hid_event_get_float_fn)(CFTypeRef, uint32_t);

static omni_hid_client_create_fn g_hid_create = NULL;
static omni_hid_set_matching_fn g_hid_set_matching = NULL;
static omni_hid_copy_services_fn g_hid_copy_services = NULL;
static omni_hid_service_copy_prop_fn g_hid_copy_prop = NULL;
static omni_hid_service_copy_event_fn g_hid_copy_event = NULL;
static omni_hid_event_get_float_fn g_hid_get_float = NULL;

static void omni_load_hid_sensors_once(void *ctx) {
    (void)ctx;
    void *handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (handle != NULL) {
        g_hid_create = (omni_hid_client_create_fn)dlsym(handle, "IOHIDEventSystemClientCreate");
        g_hid_set_matching = (omni_hid_set_matching_fn)dlsym(handle, "IOHIDEventSystemClientSetMatching");
        g_hid_copy_services = (omni_hid_copy_services_fn)dlsym(handle, "IOHIDEventSystemClientCopyServices");
        g_hid_copy_prop = (omni_hid_service_copy_prop_fn)dlsym(handle, "IOHIDServiceClientCopyProperty");
        g_hid_copy_event = (omni_hid_service_copy_event_fn)dlsym(handle, "IOHIDServiceClientCopyEvent");
        g_hid_get_float = (omni_hid_event_get_float_fn)dlsym(handle, "IOHIDEventGetFloatValue");
    }
}

static void omni_ensure_hid_sensors_loaded(void) {
    static dispatch_once_t once_token;
    dispatch_once_f(&once_token, NULL, omni_load_hid_sensors_once);
}

static bool omni_cfnumber_to_double(CFTypeRef ref, double *out_value) {
    if (ref == NULL || out_value == NULL || CFGetTypeID(ref) != CFNumberGetTypeID()) {
        return false;
    }
    return CFNumberGetValue((CFNumberRef)ref, kCFNumberFloat64Type, out_value);
}

static bool omni_cfnumber_to_u64(CFTypeRef ref, uint64_t *out_value) {
    if (ref == NULL || out_value == NULL || CFGetTypeID(ref) != CFNumberGetTypeID()) {
        return false;
    }
    int64_t signed_val = 0;
    if (!CFNumberGetValue((CFNumberRef)ref, kCFNumberSInt64Type, &signed_val) || signed_val < 0) {
        return false;
    }
    *out_value = (uint64_t)signed_val;
    return true;
}
#endif

static pthread_mutex_t g_cpu_ticks_mutex = PTHREAD_MUTEX_INITIALIZER;
static uint32_t g_cpu_prev_raw32[256][CPU_STATE_MAX];
static uint64_t g_cpu_accum64[256][CPU_STATE_MAX];
static natural_t g_cpu_tracked_cores = 0;

omni_cpu_ticks_t omni_read_cpu_ticks(void) {
    omni_cpu_ticks_t snap = {0};
#ifdef __APPLE__
    natural_t cpu_count = 0;
    processor_info_array_t cpu_info = NULL;
    mach_msg_type_number_t num_cpu_info = 0;
    kern_return_t kr = host_processor_info(
        mach_host_self(),
        PROCESSOR_CPU_LOAD_INFO,
        &cpu_count,
        &cpu_info,
        &num_cpu_info
    );
    if (kr == KERN_SUCCESS && cpu_info != NULL && cpu_count > 0) {
        pthread_mutex_lock(&g_cpu_ticks_mutex);
        natural_t limit = cpu_count < 256 ? cpu_count : 256;
        if (g_cpu_tracked_cores != limit) {
            memset(g_cpu_prev_raw32, 0, sizeof(g_cpu_prev_raw32));
            memset(g_cpu_accum64, 0, sizeof(g_cpu_accum64));
            for (natural_t i = 0; i < limit; i++) {
                size_t base = (size_t)i * CPU_STATE_MAX;
                if (base + CPU_STATE_NICE >= (size_t)num_cpu_info) {
                    break;
                }
                for (int s = 0; s < CPU_STATE_MAX; s++) {
                    uint32_t val = (uint32_t)cpu_info[base + s];
                    g_cpu_prev_raw32[i][s] = val;
                    g_cpu_accum64[i][s] = (uint64_t)val;
                }
            }
            g_cpu_tracked_cores = limit;
        } else {
            for (natural_t i = 0; i < limit; i++) {
                size_t base = (size_t)i * CPU_STATE_MAX;
                if (base + CPU_STATE_NICE >= (size_t)num_cpu_info) {
                    break;
                }
                for (int s = 0; s < CPU_STATE_MAX; s++) {
                    uint32_t curr32 = (uint32_t)cpu_info[base + s];
                    // 无符号 32 位差值自然跨越单个核在运行 >49 天后的计数器回绕
                    uint32_t delta32 = curr32 - g_cpu_prev_raw32[i][s];
                    g_cpu_prev_raw32[i][s] = curr32;
                    g_cpu_accum64[i][s] += (uint64_t)delta32;
                }
            }
        }
        for (natural_t i = 0; i < limit; i++) {
            snap.user_ticks += g_cpu_accum64[i][CPU_STATE_USER];
            snap.system_ticks += g_cpu_accum64[i][CPU_STATE_SYSTEM];
            snap.idle_ticks += g_cpu_accum64[i][CPU_STATE_IDLE];
            snap.nice_ticks += g_cpu_accum64[i][CPU_STATE_NICE];
        }
        pthread_mutex_unlock(&g_cpu_ticks_mutex);
        vm_deallocate(mach_task_self(), (vm_address_t)cpu_info, (vm_size_t)num_cpu_info * sizeof(integer_t));
        snap.core_count = (uint32_t)cpu_count;
        snap.success = true;
    }

    double loads[3] = {0.0, 0.0, 0.0};
    if (getloadavg(loads, 3) == 3) {
        snap.load_avg_1m = loads[0];
        snap.load_avg_5m = loads[1];
        snap.load_avg_15m = loads[2];
    }
#endif
    return snap;
}

bool omni_compute_cpu_usage_percent(
    omni_cpu_ticks_t prev,
    omni_cpu_ticks_t curr,
    double *out_total_percent,
    double *out_user_percent,
    double *out_system_percent
) {
    if (!prev.success || !curr.success) {
        return false;
    }
    if (curr.user_ticks < prev.user_ticks ||
        curr.system_ticks < prev.system_ticks ||
        curr.idle_ticks < prev.idle_ticks ||
        curr.nice_ticks < prev.nice_ticks) {
        return false;
    }
    uint64_t user_d = curr.user_ticks - prev.user_ticks;
    uint64_t sys_d = curr.system_ticks - prev.system_ticks;
    uint64_t idle_d = curr.idle_ticks - prev.idle_ticks;
    uint64_t nice_d = curr.nice_ticks - prev.nice_ticks;
    uint64_t total_d = user_d + sys_d + idle_d + nice_d;
    if (total_d == 0) {
        return false;
    }

    double user_pct = ((double)(user_d + nice_d) / (double)total_d) * 100.0;
    double sys_pct = ((double)sys_d / (double)total_d) * 100.0;
    double total_pct = user_pct + sys_pct;

    if (total_pct < 0.0) total_pct = 0.0;
    if (total_pct > 100.0) total_pct = 100.0;
    if (user_pct < 0.0) user_pct = 0.0;
    if (user_pct > 100.0) user_pct = 100.0;
    if (sys_pct < 0.0) sys_pct = 0.0;
    if (sys_pct > 100.0) sys_pct = 100.0;

    if (out_total_percent != NULL) *out_total_percent = total_pct;
    if (out_user_percent != NULL) *out_user_percent = user_pct;
    if (out_system_percent != NULL) *out_system_percent = sys_pct;
    return true;
}

omni_cpu_cluster_ticks_t omni_read_cpu_cluster_ticks(void) {
    omni_cpu_cluster_ticks_t snap = {0};
#ifdef __APPLE__
    int32_t nperf = 0;
    size_t nperf_len = sizeof(nperf);
    if (sysctlbyname("hw.nperflevels", &nperf, &nperf_len, NULL, 0) != 0 || nperf < 2) {
        return snap;
    }
    int32_t p_cores = 0;
    int32_t e_cores = 0;
    size_t p_len = sizeof(p_cores);
    size_t e_len = sizeof(e_cores);
    if (sysctlbyname("hw.perflevel0.logicalcpu", &p_cores, &p_len, NULL, 0) != 0 ||
        sysctlbyname("hw.perflevel1.logicalcpu", &e_cores, &e_len, NULL, 0) != 0 ||
        p_cores <= 0 || e_cores <= 0) {
        return snap;
    }

    omni_cpu_ticks_t base_refresh = omni_read_cpu_ticks();
    if (!base_refresh.success) {
        return snap;
    }

    pthread_mutex_lock(&g_cpu_ticks_mutex);
    natural_t total_tracked = g_cpu_tracked_cores;
    uint32_t needed = (uint32_t)e_cores + (uint32_t)p_cores;
    if (total_tracked >= needed && needed <= 256) {
        // Apple Silicon XNU 逻辑核排序：前段 0..<e_cores 为能效核，随后 p_cores 为性能核
        for (uint32_t i = 0; i < (uint32_t)e_cores; i++) {
            uint64_t active = g_cpu_accum64[i][CPU_STATE_USER] +
                              g_cpu_accum64[i][CPU_STATE_SYSTEM] +
                              g_cpu_accum64[i][CPU_STATE_NICE];
            snap.e_active_ticks += active;
            snap.e_total_ticks += active + g_cpu_accum64[i][CPU_STATE_IDLE];
        }
        for (uint32_t i = (uint32_t)e_cores; i < needed; i++) {
            uint64_t active = g_cpu_accum64[i][CPU_STATE_USER] +
                              g_cpu_accum64[i][CPU_STATE_SYSTEM] +
                              g_cpu_accum64[i][CPU_STATE_NICE];
            snap.p_active_ticks += active;
            snap.p_total_ticks += active + g_cpu_accum64[i][CPU_STATE_IDLE];
        }
        snap.p_core_count = (uint32_t)p_cores;
        snap.e_core_count = (uint32_t)e_cores;
        snap.supported = true;
    }
    pthread_mutex_unlock(&g_cpu_ticks_mutex);
#endif
    return snap;
}

bool omni_compute_cpu_cluster_usage_percent(
    omni_cpu_cluster_ticks_t prev,
    omni_cpu_cluster_ticks_t curr,
    double *out_p_percent,
    double *out_e_percent
) {
    if (!prev.supported || !curr.supported ||
        curr.p_total_ticks <= prev.p_total_ticks ||
        curr.e_total_ticks <= prev.e_total_ticks ||
        curr.p_active_ticks < prev.p_active_ticks ||
        curr.e_active_ticks < prev.e_active_ticks) {
        return false;
    }
    uint64_t p_total_d = curr.p_total_ticks - prev.p_total_ticks;
    uint64_t p_act_d = curr.p_active_ticks - prev.p_active_ticks;
    uint64_t e_total_d = curr.e_total_ticks - prev.e_total_ticks;
    uint64_t e_act_d = curr.e_active_ticks - prev.e_active_ticks;

    double p_pct = ((double)p_act_d / (double)p_total_d) * 100.0;
    double e_pct = ((double)e_act_d / (double)e_total_d) * 100.0;
    if (p_pct < 0.0) p_pct = 0.0;
    if (p_pct > 100.0) p_pct = 100.0;
    if (e_pct < 0.0) e_pct = 0.0;
    if (e_pct > 100.0) e_pct = 100.0;

    if (out_p_percent != NULL) *out_p_percent = p_pct;
    if (out_e_percent != NULL) *out_e_percent = e_pct;
    return true;
}

bool omni_compute_memory_pressure_percent(int32_t raw_available_level, int32_t *out_percent) {
    if (out_percent == NULL || raw_available_level < 0 || raw_available_level > 100) {
        return false;
    }
    *out_percent = 100 - raw_available_level;
    return true;
}

omni_memory_snapshot_t omni_read_memory_snapshot(void) {
    omni_memory_snapshot_t snap = {0};
#ifdef __APPLE__
    uint64_t mem_total = 0;
    size_t mem_len = sizeof(mem_total);
    if (sysctlbyname("hw.memsize", &mem_total, &mem_len, NULL, 0) != 0 || mem_total == 0) {
        return snap;
    }
    snap.total_bytes = mem_total;

    vm_size_t page_size = 0;
    if (host_page_size(mach_host_self(), &page_size) != KERN_SUCCESS || page_size == 0) {
        page_size = 4096;
    }

    vm_statistics64_data_t vm_stat;
    memset(&vm_stat, 0, sizeof(vm_stat));
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&vm_stat, &count) == KERN_SUCCESS) {
        uint64_t ps = (uint64_t)page_size;
        uint64_t app_pages = (vm_stat.internal_page_count > vm_stat.purgeable_count)
            ? (uint64_t)(vm_stat.internal_page_count - vm_stat.purgeable_count)
            : 0;
        snap.app_bytes = app_pages * ps;
        snap.wired_bytes = (uint64_t)vm_stat.wire_count * ps;
        snap.compressed_bytes = (uint64_t)vm_stat.compressor_page_count * ps;
        snap.used_bytes = snap.app_bytes + snap.wired_bytes + snap.compressed_bytes;
        if (snap.used_bytes > snap.total_bytes) {
            snap.used_bytes = snap.total_bytes;
        }
        snap.cached_bytes = ((uint64_t)vm_stat.external_page_count + (uint64_t)vm_stat.purgeable_count) * ps;
        snap.purgeable_bytes = (uint64_t)vm_stat.purgeable_count * ps;
        snap.free_bytes = (snap.total_bytes > snap.used_bytes)
            ? (snap.total_bytes - snap.used_bytes)
            : (uint64_t)vm_stat.free_count * ps;
        snap.success = true;
    }

    struct xsw_usage xsw;
    memset(&xsw, 0, sizeof(xsw));
    size_t xsw_len = sizeof(xsw);
    if (sysctlbyname("vm.swapusage", &xsw, &xsw_len, NULL, 0) == 0) {
        snap.swap_used_bytes = xsw.xsu_used;
        snap.swap_total_bytes = xsw.xsu_total;
    }

    int32_t pressure = 0;
    size_t p_len = sizeof(pressure);
    if (sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &p_len, NULL, 0) == 0) {
        snap.pressure_level = pressure;
    }

    int32_t avail_level = -1;
    size_t avail_len = sizeof(avail_level);
    if (sysctlbyname("kern.memorystatus_level", &avail_level, &avail_len, NULL, 0) == 0 &&
        avail_len == sizeof(avail_level)) {
        int32_t pct = 0;
        if (omni_compute_memory_pressure_percent(avail_level, &pct)) {
            snap.pressure_percent = pct;
            snap.has_pressure_percent = true;
        }
    }
#endif
    return snap;
}

omni_gpu_snapshot_t omni_read_gpu_utilization(void) {
    omni_gpu_snapshot_t snap = {0.0, false};
#ifdef __APPLE__
    io_iterator_t iter = IO_OBJECT_NULL;
    CFMutableDictionaryRef matching = IOServiceMatching("IOAccelerator");
    if (matching == NULL) {
        return snap;
    }
    if (IOServiceGetMatchingServices(MACH_PORT_NULL, matching, &iter) != kIOReturnSuccess) {
        return snap;
    }

    static const char *keys[] = {
        "Device Utilization %",
        "Renderer Utilization %",
        "Tiler Utilization %",
        "GPU Activity(%)",
        "GPU Core Utilization"
    };
    double best = 0.0;
    bool found = false;
    io_object_t service = IO_OBJECT_NULL;
    while ((service = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
        CFTypeRef statsRef = IORegistryEntryCreateCFProperty(service, CFSTR("PerformanceStatistics"), kCFAllocatorDefault, 0);
        if (statsRef != NULL && CFGetTypeID(statsRef) == CFDictionaryGetTypeID()) {
            CFDictionaryRef dict = (CFDictionaryRef)statsRef;
            for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
                CFStringRef keyStr = CFStringCreateWithCString(kCFAllocatorDefault, keys[i], kCFStringEncodingUTF8);
                if (keyStr != NULL) {
                    CFTypeRef valRef = CFDictionaryGetValue(dict, keyStr);
                    CFRelease(keyStr);
                    double val = 0.0;
                    if (omni_cfnumber_to_double(valRef, &val) && val >= 0.0) {
                        // Intel 显卡的 GPU Core Utilization 常以 10_000_000 为分母，归一化到 0..100
                        if (strcmp(keys[i], "GPU Core Utilization") == 0 && val > 100.0) {
                            val = val / 10000000.0;
                        }
                        if (val >= 0.0 && val <= 100.0) {
                            if (!found || val > best) {
                                best = val;
                            }
                            found = true;
                        }
                    }
                }
            }
        }
        if (statsRef != NULL) CFRelease(statsRef);
        IOObjectRelease(service);
    }
    IOObjectRelease(iter);
    if (found) {
        snap.utilization_percent = best;
        snap.supported = true;
    }
#endif
    return snap;
}

omni_thermal_snapshot_t omni_read_thermal_snapshot(void) {
    omni_thermal_snapshot_t snap;
    memset(&snap, 0, sizeof(snap));
#ifdef __APPLE__
    io_service_t smcService = IOServiceGetMatchingService(MACH_PORT_NULL, IOServiceMatching("AppleSMC"));
    if (smcService != IO_OBJECT_NULL) {
        io_connect_t conn = IO_OBJECT_NULL;
        kern_return_t kr = IOServiceOpen(smcService, mach_task_self(), 0, &conn);
        IOObjectRelease(smcService);
        if (kr == kIOReturnSuccess && conn != IO_OBJECT_NULL) {
            static const char *cpu_keys[] = {
                // Apple M1/M2/M3/M4 系列（pACC / eACC / 封装温度）
                "Tp09", "Tp0T", "Tp01", "Tp02", "Tp04", "Tp05", "Tp06", "Tp0A",
                "Tp0C", "Tp0D", "Tp0E", "Tp0H", "Tp0L", "Tp0P", "Tp0V", "Tp0X", "Tp0Y",
                "Tp0a", "Tp0b", "Tp0c", "Tp0d", "Tp0e", "Tp0f", "Tp0g", "Tp0h", "Tp0j",
                "Tp1h", "Tp1t", "Tp1p", "Tp1l",
                "Te04", "Te05", "Te09", "Te0F", "Te0H", "Te0L", "Te0P", "Te0S",
                "Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E",
                "Tf44", "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E",
                "Tc0a", "Tc0b",
                // Intel 系列
                "TC0P", "TC0D", "TC0E", "TC0F", "TC0H", "TC0C", "TCXC", "TCXc",
                "TC1C", "TC2C", "TC3C", "TC4C"
            };
            double cpu_sum = 0.0;
            double cpu_max = 0.0;
            int cpu_cnt = 0;
            for (size_t i = 0; i < sizeof(cpu_keys) / sizeof(cpu_keys[0]); i++) {
                double val = 0.0;
                if (omni_smc_read_float_key(conn, cpu_keys[i], &val) && val >= 15.0 && val <= 120.0) {
                    cpu_sum += val;
                    if (cpu_cnt == 0 || val > cpu_max) {
                        cpu_max = val;
                    }
                    cpu_cnt++;
                }
            }
            if (cpu_cnt > 0) {
                snap.cpu_celsius = cpu_sum / (double)cpu_cnt;
                snap.has_cpu_celsius = true;
                snap.cpu_max_celsius = cpu_max;
                snap.has_cpu_max_celsius = true;
            }

            static const char *gpu_keys[] = {
                "Tg04", "Tg05", "Tg06", "Tg0C", "Tg0D", "Tg0E", "Tg0L", "Tg0T",
                "Tg0a", "Tg0b", "Tg0f", "Tg0j", "Tg1b", "Tg1e", "Tg1f", "Tg1j",
                "TG0P", "TG0D", "TGDD"
            };
            double gpu_sum = 0.0;
            int gpu_cnt = 0;
            for (size_t i = 0; i < sizeof(gpu_keys) / sizeof(gpu_keys[0]); i++) {
                double val = 0.0;
                if (omni_smc_read_float_key(conn, gpu_keys[i], &val) && val >= 15.0 && val <= 120.0) {
                    gpu_sum += val;
                    gpu_cnt++;
                }
            }
            if (gpu_cnt > 0) {
                snap.gpu_celsius = gpu_sum / (double)gpu_cnt;
                snap.has_gpu_celsius = true;
            }

            static const char *soc_keys[] = {"Ts0P", "Ts1P", "Ts0S", "TPCD"};
            for (size_t i = 0; i < sizeof(soc_keys) / sizeof(soc_keys[0]); i++) {
                double val = 0.0;
                if (omni_smc_read_float_key(conn, soc_keys[i], &val) && val >= 15.0 && val <= 120.0) {
                    snap.soc_celsius = val;
                    snap.has_soc_celsius = true;
                    break;
                }
            }

            static const char *fan_keys[] = {"F0Ac", "F1Ac", "F2Ac", "F3Ac"};
            for (size_t i = 0; i < 4; i++) {
                double rpm = 0.0;
                if (omni_smc_read_float_key(conn, fan_keys[i], &rpm) && rpm >= 0.0 && rpm < 15000.0) {
                    snap.fan_rpm[snap.fan_count++] = rpm;
                }
            }
            IOServiceClose(conn);
        }
    }

    // Apple Silicon IOHIDEventSystemClient 温度传感器兜底（当 SMC 未暴露 CPU/SoC 核心温度时）
    if (!snap.has_cpu_celsius || !snap.has_gpu_celsius || !snap.has_soc_celsius) {
        omni_ensure_hid_sensors_loaded();
        if (g_hid_create && g_hid_set_matching && g_hid_copy_services && g_hid_copy_prop && g_hid_copy_event && g_hid_get_float) {
            CFTypeRef client = g_hid_create(kCFAllocatorDefault);
            if (client != NULL) {
                int page = 0xFF00;
                int usage = 0x0005;
                CFNumberRef pageNum = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &page);
                CFNumberRef usageNum = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &usage);
                if (pageNum != NULL && usageNum != NULL) {
                    const void *k[2] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
                    const void *v[2] = {pageNum, usageNum};
                    CFDictionaryRef match = CFDictionaryCreate(
                        kCFAllocatorDefault, k, v, 2,
                        &kCFTypeDictionaryKeyCallBacks,
                        &kCFTypeDictionaryValueCallBacks
                    );
                    if (match != NULL) {
                        g_hid_set_matching(client, match);
                        CFArrayRef services = g_hid_copy_services(client);
                        if (services != NULL) {
                            double hid_cpu_sum = 0.0; double hid_cpu_max = 0.0; int hid_cpu_cnt = 0;
                            double hid_gpu_sum = 0.0; int hid_gpu_cnt = 0;
                            double hid_soc_sum = 0.0; double hid_soc_max = 0.0; int hid_soc_cnt = 0;
                            char seen_names[64][64];
                            memset(seen_names, 0, sizeof(seen_names));
                            size_t seen_count = 0;
                            CFIndex n = CFArrayGetCount(services);
                            for (CFIndex i = 0; i < n; i++) {
                                CFTypeRef svc = CFArrayGetValueAtIndex(services, i);
                                if (svc == NULL) continue;
                                CFTypeRef event = g_hid_copy_event(svc, 15, NULL, 0); // kIOHIDEventTypeTemperature = 15
                                if (event == NULL) continue;
                                double temp = g_hid_get_float(event, (uint32_t)(15 << 16));
                                CFRelease(event);
                                if (temp < 15.0 || temp > 120.0) continue;

                                char name_buf[128] = {0};
                                CFTypeRef prodRef = g_hid_copy_prop(svc, CFSTR("Product"));
                                if (prodRef != NULL) {
                                    if (CFGetTypeID(prodRef) == CFStringGetTypeID()) {
                                        CFStringGetCString((CFStringRef)prodRef, name_buf, sizeof(name_buf), kCFStringEncodingUTF8);
                                    }
                                    CFRelease(prodRef);
                                }
                                if (name_buf[0] != '\0') {
                                    char dedup_key[64];
                                    snprintf(dedup_key, sizeof(dedup_key), "%.63s", name_buf);
                                    bool already_seen = false;
                                    for (size_t s = 0; s < seen_count; s++) {
                                        if (strncmp(seen_names[s], dedup_key, sizeof(dedup_key)) == 0) {
                                            already_seen = true;
                                            break;
                                        }
                                    }
                                    if (already_seen) {
                                        continue;
                                    }
                                    if (seen_count < 64) {
                                        memcpy(seen_names[seen_count], dedup_key, sizeof(dedup_key));
                                        seen_count++;
                                    }
                                }
                                if (strstr(name_buf, "pACC") != NULL || strstr(name_buf, "eACC") != NULL || strstr(name_buf, "tdie") != NULL || strstr(name_buf, "CPU") != NULL) {
                                    hid_cpu_sum += temp;
                                    if (hid_cpu_cnt == 0 || temp > hid_cpu_max) {
                                        hid_cpu_max = temp;
                                    }
                                    hid_cpu_cnt++;
                                } else if (strstr(name_buf, "GPU") != NULL) {
                                    hid_gpu_sum += temp;
                                    hid_gpu_cnt++;
                                } else {
                                    hid_soc_sum += temp;
                                    if (hid_soc_cnt == 0 || temp > hid_soc_max) {
                                        hid_soc_max = temp;
                                    }
                                    hid_soc_cnt++;
                                }
                            }
                            if (!snap.has_cpu_celsius && hid_cpu_cnt > 0) {
                                snap.cpu_celsius = hid_cpu_sum / (double)hid_cpu_cnt;
                                snap.has_cpu_celsius = true;
                                snap.cpu_max_celsius = hid_cpu_max;
                                snap.has_cpu_max_celsius = true;
                            }
                            if (!snap.has_gpu_celsius && hid_gpu_cnt > 0) {
                                snap.gpu_celsius = hid_gpu_sum / (double)hid_gpu_cnt;
                                snap.has_gpu_celsius = true;
                            }
                            if (!snap.has_soc_celsius && hid_soc_cnt > 0) {
                                snap.soc_celsius = hid_soc_sum / (double)hid_soc_cnt;
                                snap.has_soc_celsius = true;
                            } else if (!snap.has_cpu_celsius && hid_soc_cnt > 0) {
                                snap.cpu_celsius = hid_soc_sum / (double)hid_soc_cnt;
                                snap.has_cpu_celsius = true;
                                snap.cpu_max_celsius = hid_soc_max;
                                snap.has_cpu_max_celsius = true;
                            }
                            CFRelease(services);
                        }
                        CFRelease(match);
                    }
                }
                if (pageNum != NULL) CFRelease(pageNum);
                if (usageNum != NULL) CFRelease(usageNum);
                CFRelease(client);
            }
        }
    }
#endif
    return snap;
}

omni_disk_snapshot_t omni_read_disk_snapshot(void) {
    omni_disk_snapshot_t snap = {0};
#ifdef __APPLE__
    struct statfs fs;
    if (statfs("/", &fs) == 0 && fs.f_bsize > 0 && fs.f_blocks > 0) {
        uint64_t block_size = (uint64_t)fs.f_bsize;
        snap.total_bytes = (uint64_t)fs.f_blocks * block_size;
        snap.available_bytes = (uint64_t)fs.f_bavail * block_size;
        snap.space_supported = true;
    }

    io_iterator_t iter = IO_OBJECT_NULL;
    CFMutableDictionaryRef matching = IOServiceMatching("IOBlockStorageDriver");
    if (matching != NULL && IOServiceGetMatchingServices(MACH_PORT_NULL, matching, &iter) == kIOReturnSuccess) {
        io_object_t driver = IO_OBJECT_NULL;
        while ((driver = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            CFTypeRef statsRef = IORegistryEntryCreateCFProperty(driver, CFSTR("Statistics"), kCFAllocatorDefault, 0);
            if (statsRef != NULL && CFGetTypeID(statsRef) == CFDictionaryGetTypeID()) {
                CFDictionaryRef dict = (CFDictionaryRef)statsRef;
                uint64_t r = 0, w = 0;
                if (omni_cfnumber_to_u64(CFDictionaryGetValue(dict, CFSTR("Bytes (Read)")), &r)) {
                    snap.read_bytes_total += r;
                    snap.io_supported = true;
                }
                if (omni_cfnumber_to_u64(CFDictionaryGetValue(dict, CFSTR("Bytes (Write)")), &w)) {
                    snap.write_bytes_total += w;
                    snap.io_supported = true;
                }
            }
            if (statsRef != NULL) CFRelease(statsRef);
            IOObjectRelease(driver);
        }
        IOObjectRelease(iter);
    }
#endif
    return snap;
}

#if defined(__APPLE__) && defined(__aarch64__)
typedef const void *omni_ioreport_sub_t;
typedef CFDictionaryRef (*omni_ior_copy_group_fn)(CFStringRef, CFStringRef, uint64_t, uint64_t, uint64_t);
typedef void (*omni_ior_merge_fn)(CFMutableDictionaryRef, CFDictionaryRef, CFTypeRef);
typedef omni_ioreport_sub_t (*omni_ior_create_sub_fn)(void *, CFMutableDictionaryRef, CFMutableDictionaryRef *, uint64_t, CFTypeRef);
typedef CFDictionaryRef (*omni_ior_create_samples_fn)(omni_ioreport_sub_t, CFMutableDictionaryRef, CFTypeRef);
typedef CFStringRef (*omni_ior_get_str_fn)(CFDictionaryRef);
typedef int64_t (*omni_ior_get_int_fn)(CFDictionaryRef, int32_t);

static pthread_mutex_t g_dcp_mutex = PTHREAD_MUTEX_INITIALIZER;
static CFMutableDictionaryRef g_dcp_channels = NULL;
static omni_ioreport_sub_t g_dcp_subscription = NULL;
static omni_ior_create_samples_fn g_ior_create_samples = NULL;
static omni_ior_get_str_fn g_ior_get_group = NULL;
static omni_ior_get_str_fn g_ior_get_subgroup = NULL;
static omni_ior_get_int_fn g_ior_get_int = NULL;
static bool g_dcp_init_attempted = false;

static int omni_dcp_group_index(CFStringRef groupRef) {
    if (groupRef == NULL) return -1;
    if (CFEqual(groupRef, CFSTR("DCP"))) return 0;
    if (CFEqual(groupRef, CFSTR("DCP0"))) return 1;
    if (CFEqual(groupRef, CFSTR("DCPEXT0"))) return 2;
    if (CFEqual(groupRef, CFSTR("DCPEXT1"))) return 3;
    if (CFEqual(groupRef, CFSTR("DCPEXT2"))) return 4;
    if (CFEqual(groupRef, CFSTR("DCPEXT3"))) return 5;
    return -1;
}

static void omni_ensure_dcp_subscription_locked(void) {
    if (g_dcp_init_attempted) return;
    g_dcp_init_attempted = true;

    void *handle = dlopen("/usr/lib/libIOReport.dylib", RTLD_LAZY);
    if (handle == NULL) return;

    omni_ior_copy_group_fn copy_group = (omni_ior_copy_group_fn)dlsym(handle, "IOReportCopyChannelsInGroup");
    omni_ior_merge_fn merge_fn = (omni_ior_merge_fn)dlsym(handle, "IOReportMergeChannels");
    omni_ior_create_sub_fn create_sub = (omni_ior_create_sub_fn)dlsym(handle, "IOReportCreateSubscription");
    g_ior_create_samples = (omni_ior_create_samples_fn)dlsym(handle, "IOReportCreateSamples");
    g_ior_get_group = (omni_ior_get_str_fn)dlsym(handle, "IOReportChannelGetGroup");
    g_ior_get_subgroup = (omni_ior_get_str_fn)dlsym(handle, "IOReportChannelGetSubGroup");
    g_ior_get_int = (omni_ior_get_int_fn)dlsym(handle, "IOReportSimpleGetIntegerValue");

    if (!copy_group || !merge_fn || !create_sub || !g_ior_create_samples || !g_ior_get_group || !g_ior_get_subgroup || !g_ior_get_int) {
        return;
    }

    static const char *kDCPGroups[6] = {"DCP", "DCP0", "DCPEXT0", "DCPEXT1", "DCPEXT2", "DCPEXT3"};
    CFMutableDictionaryRef merged = NULL;
    for (size_t i = 0; i < 6; i++) {
        CFStringRef groupName = CFStringCreateWithCString(kCFAllocatorDefault, kDCPGroups[i], kCFStringEncodingUTF8);
        if (groupName == NULL) continue;
        CFDictionaryRef ch = copy_group(groupName, CFSTR("swap"), 0, 0, 0);
        CFRelease(groupName);
        if (ch == NULL) continue;
        if (merged == NULL) {
            merged = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, ch);
        } else {
            merge_fn(merged, ch, NULL);
        }
        CFRelease(ch);
    }
    if (merged == NULL) return;

    if (CFDictionaryGetValue(merged, CFSTR("IOReportChannels")) == NULL) {
        CFRelease(merged);
        return;
    }

    CFMutableDictionaryRef subbed = NULL;
    omni_ioreport_sub_t sub = create_sub(NULL, merged, &subbed, 0, NULL);
    if (subbed != NULL) {
        CFRelease(subbed);
    }
    if (sub == NULL) {
        CFRelease(merged);
        return;
    }
    g_dcp_channels = merged;
    g_dcp_subscription = sub;
}
#endif

omni_display_swap_counters_t omni_read_display_swap_counters(void) {
    omni_display_swap_counters_t result;
    memset(&result, 0, sizeof(result));
    result.group_count = 6;
#if defined(__APPLE__) && defined(__aarch64__)
    pthread_mutex_lock(&g_dcp_mutex);
    omni_ensure_dcp_subscription_locked();
    if (g_dcp_subscription != NULL && g_dcp_channels != NULL && g_ior_create_samples != NULL) {
        CFDictionaryRef sample = g_ior_create_samples(g_dcp_subscription, g_dcp_channels, NULL);
        if (sample != NULL) {
            CFTypeRef arrRef = CFDictionaryGetValue(sample, CFSTR("IOReportChannels"));
            if (arrRef != NULL && CFGetTypeID(arrRef) == CFArrayGetTypeID()) {
                CFArrayRef arr = (CFArrayRef)arrRef;
                CFIndex count = CFArrayGetCount(arr);
                for (CFIndex i = 0; i < count; i++) {
                    CFDictionaryRef item = (CFDictionaryRef)CFArrayGetValueAtIndex(arr, i);
                    if (item == NULL) continue;
                    CFStringRef groupRef = g_ior_get_group(item);
                    CFStringRef subRef = g_ior_get_subgroup(item);
                    if (groupRef == NULL || subRef == NULL || !CFEqual(subRef, CFSTR("swap"))) continue;
                    int idx = omni_dcp_group_index(groupRef);
                    if (idx < 0 || idx >= 6) continue;
                    int64_t val = g_ior_get_int(item, 0);
                    if (val > 0) {
                        result.group_counts[idx] += (uint64_t)val;
                    }
                    result.supported = true;
                }
            }
            CFRelease(sample);
        }
    }
    pthread_mutex_unlock(&g_dcp_mutex);
#endif
    return result;
}

bool omni_compute_display_fps(
    omni_display_swap_counters_t prev,
    omni_display_swap_counters_t curr,
    double elapsed_seconds,
    double *out_fps
) {
    if (out_fps == NULL || !prev.supported || !curr.supported || elapsed_seconds <= 0.05) {
        return false;
    }
    uint32_t count = prev.group_count < curr.group_count ? prev.group_count : curr.group_count;
    if (count > 6) count = 6;
    double max_fps = 0.0;
    bool any_valid = false;
    for (uint32_t i = 0; i < count; i++) {
        if (curr.group_counts[i] < prev.group_counts[i]) {
            continue;
        }
        uint64_t delta = curr.group_counts[i] - prev.group_counts[i];
        double fps = (double)delta / elapsed_seconds;
        if (fps > max_fps) {
            max_fps = fps;
        }
        any_valid = true;
    }
    if (!any_valid) {
        return false;
    }
    if (max_fps < 0.0) max_fps = 0.0;
    if (max_fps > 480.0) max_fps = 480.0;
    *out_fps = max_fps;
    return true;
}
