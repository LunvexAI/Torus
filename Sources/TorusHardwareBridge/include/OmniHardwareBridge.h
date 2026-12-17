#ifndef OMNI_HARDWARE_BRIDGE_H
#define OMNI_HARDWARE_BRIDGE_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 64位物理网卡累计吞吐快照（彻底规避 32 位 if_data 在 4GiB 处溢出回绕）
typedef struct {
    uint64_t total_ibytes;
    uint64_t total_obytes;
    uint32_t active_physical_if_count;
    bool success;
} omni_net_counters64_t;

/// AppleSMC 实时功率遥测快照（仅在面板展开或依赖瓦数槽位时执行只读短连接采样）
typedef struct {
    double adapter_input_watts;     // PDTR 适配器输入功率 (W)
    double battery_charge_watts;    // 充放电功率 (W，正为充，负为放)
    double system_load_watts;       // PSTR 系统总功耗 (W)
    double backlight_watts;         // PDBR 内置屏幕背光功率 (W)
    /// D1..D4 的 DnJV 电压与 DnJI 电流。只有对应 has_port_rail 为 true 时数值才有效；
    /// 瓦数由调用方计算为电压乘电流。键不存在时不得当成 0W。
    double port_volts[4];
    double port_amps[4];
    bool has_port_rail[4];
    bool supported;
} omni_smc_power_flow_t;

/// 通过 Darwin sysctl(CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0) 读取所有 UP 且非回环/非虚拟隧道的物理网卡 64位字节数
/// 仅汇总 en* (Ethernet/Wi-Fi) 与 pdp_ip* (蜂窝热点)，排除 lo0、utun* (VPN)、bridge*、awdl0、llw0 重复计费
omni_net_counters64_t omni_read_net_counters64(void);

/// 解析 Darwin NET_RT_IFLIST2 原始缓冲区并汇总物理接口 64 位字节数（供单元测试验证短消息穿插不中断）
omni_net_counters64_t omni_parse_iflist2_buffer(const uint8_t *buf, size_t len);

/// 判断网卡名称是否属于需要计费的物理接口（供单元测试直接验证过滤规则）
bool omni_is_counted_physical_interface(const char *if_name, int32_t if_flags);

/// 读取 AppleSMC 功率流向指标（若在非 AppleSMC 环境或无硬件权限则安全返回 supported = false）
omni_smc_power_flow_t omni_smc_read_power_flow(void);

/// 读取电池包温度（°C）。依次尝试 SMC key TB0T / TB1T / TB2T，
/// 支持 flt / sp78 / fpe2 三种数据类型；读不到或数值超出 -20°C~80°C 返回 false。
/// 调用方不得用缺失值猜温度。
bool omni_smc_read_battery_temperature(double *out_celsius);

/// 将 4 字符 SMC Key（如 "PDTR"）编码为大端 32位无符号整数（供单元测试验证编码正确性）
uint32_t omni_smc_fourcc_to_uint32(const char *key);

/// AppleSMC 硬件充电限制/停充只读探测与写入控制契约
typedef struct {
    bool supported;
    bool charging_inhibited;
    int32_t hardware_limit_percent; // Intel BCLM 返回 50~100；Apple Silicon 仅停充开关 CHTE/CH0B/CH0C 时返回 -1
    char backend_key[8];
} omni_smc_charge_limit_status_t;

/// 将充电上限百分比安全钳制到 [50, 100] 区间
int32_t omni_smc_clamp_charge_limit_percent(int32_t percent);

/// 判定 CHTE (4 字节或 1 字节) 读数是否处于停充状态
bool omni_smc_chte_is_inhibited(const uint8_t *bytes, uint32_t size);

/// 按 CHTE 键长 (4 字节或 1 字节) 编码停充/恢复负载
void omni_smc_chte_encode_payload(bool inhibit, uint32_t size, uint8_t *out_bytes);

/// 只读探测当前设备 AppleSMC 充电限制键（CHTE / CH0B / CH0C / BCLM）与停充状态；无键或台式机诚实返回 supported = false
omni_smc_charge_limit_status_t omni_smc_read_charge_limit(void);

/// 向 AppleSMC 写入停充开关（CHTE/CH0B/CH0C）或百分比上限（BCLM）并强制执行 read-back 回读校验；需要 root 特权助手权限
bool omni_smc_write_charge_control(
    bool inhibit_charging,
    int32_t bclm_percent,
    char *out_backend_key,
    size_t key_len,
    char *out_error,
    size_t err_len
);

/// DDC/CI VCP 标准控制码定义
typedef enum {
    OMNI_DDC_VCP_BRIGHTNESS   = 0x10,
    OMNI_DDC_VCP_CONTRAST     = 0x12,
    OMNI_DDC_VCP_INPUT_SOURCE = 0x60,
    OMNI_DDC_VCP_VOLUME       = 0x62,
    OMNI_DDC_VCP_MUTE         = 0x8D
} omni_ddc_vcp_code_t;

/// 构造标准 DDC/CI Set VCP 7字节 I2C 负载包（含 0x6E 目标地址异或校验和）
void omni_ddc_build_set_vcp_packet(uint8_t vcp_code, uint16_t value, uint8_t *out_packet);

/// 构造标准 DDC/CI Get VCP 5字节 I2C 请求包（含 0x6E 目标地址异或校验和）
/// 布局：0x51 0x82 0x01 <vcp_code> <checksum>
void omni_ddc_build_get_vcp_packet(uint8_t vcp_code, uint8_t *out_packet);

/// 校验 DDC/CI Reply 报文校验和并解析当前值与最大值
bool omni_ddc_parse_reply_packet(
    const uint8_t *packet,
    size_t length,
    uint8_t expected_vcp,
    uint16_t *out_current,
    uint16_t *out_max
);

/// 判断目标显示器身份 (vendor/model/serial) 与 IORegistry 候选服务是否匹配。
/// target_vendor 或 target_model 为 0 时返回 false；当双方均提供非 0 serial 时必须相等。
bool omni_ddc_display_identity_matches(
    uint32_t target_vendor,
    uint32_t target_model,
    uint32_t target_serial,
    uint32_t cand_vendor,
    uint32_t cand_model,
    uint32_t cand_serial
);

/// 按目标显示器身份（vendor/model/serial + 当前外接显示器数量）精准路由发送 DDC/CI VCP 指令。
/// 多台外接显示器场景下绝不群发或错发至其它屏幕。
bool omni_ddc_send_vcp_command_for_display(
    uint32_t display_id,
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    uint32_t external_count,
    uint8_t vcp_code,
    uint16_t value
);

/// 按目标显示器身份精准路由读取 DDC/CI VCP 当前值与量程上限。
/// 无法从硬件读回或无法唯一归属时一律返回 false，严禁猜测或借用其它屏幕读数。
bool omni_ddc_read_vcp_value_for_display(
    uint32_t display_id,
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    uint32_t external_count,
    uint8_t vcp_code,
    uint16_t *out_current,
    uint16_t *out_max
);

/// 从 IORegistry DisplayAttributes 读取真实显示器名称（如 "LG UltraFine"）；读不到返回 false。
bool omni_ddc_read_display_name(
    uint32_t vendor,
    uint32_t model,
    uint32_t serial,
    char *out_buf,
    size_t buf_size
);

/// 向外接显示器发送 DDC/CI VCP 设置指令（兼容旧调用方，等价于单屏外接默认路由）
bool omni_ddc_send_vcp_command(uint32_t display_id, uint8_t vcp_code, uint16_t value);

/// 读取外接显示器 DDC/CI VCP 当前值与量程上限（兼容旧调用方，等价于单屏外接默认路由）
bool omni_ddc_read_vcp_value(
    uint32_t display_id,
    uint8_t vcp_code,
    uint16_t *out_current,
    uint16_t *out_max
);

// MARK: - 设备性能遥测（原生底层实现：Mach / IOKit / statfs / IOBlockStorageDriver）

/// CPU 各状态累计 Tick 快照（host_processor_info PROCESSOR_CPU_LOAD_INFO）
typedef struct {
    uint64_t user_ticks;
    uint64_t system_ticks;
    uint64_t idle_ticks;
    uint64_t nice_ticks;
    uint32_t core_count;
    double load_avg_1m;
    double load_avg_5m;
    double load_avg_15m;
    bool success;
} omni_cpu_ticks_t;

/// 内存占用与压缩/压力快照（host_statistics64 + vm.swapusage + memorystatus 压力等级）
typedef struct {
    uint64_t total_bytes;
    uint64_t app_bytes;
    uint64_t wired_bytes;
    uint64_t compressed_bytes;
    uint64_t used_bytes;
    uint64_t cached_bytes;
    uint64_t free_bytes;
    uint64_t swap_used_bytes;
    uint64_t swap_total_bytes;
    int32_t pressure_level; // 1 = 正常, 2 = 警告, 4 = 严重, 0 = 未知
    int32_t pressure_percent; // 0 ~ 100（100 - kern.memorystatus_level），读取失败时不伪造
    bool has_pressure_percent;
    bool success;
    uint64_t purgeable_bytes;
} omni_memory_snapshot_t;

/// GPU 利用率快照（IOAccelerator PerformanceStatistics）
typedef struct {
    double utilization_percent;
    bool supported;
} omni_gpu_snapshot_t;

/// 温度与风扇快照（AppleSMC + Apple Silicon IOHIDEventSystemClient 温度传感器）
typedef struct {
    double cpu_celsius;
    double gpu_celsius;
    double soc_celsius;
    bool has_cpu_celsius;
    bool has_gpu_celsius;
    bool has_soc_celsius;
    int32_t fan_count;
    double fan_rpm[4];
    double cpu_max_celsius;
    bool has_cpu_max_celsius;
} omni_thermal_snapshot_t;

/// Apple Silicon 性能核 (P-Core) / 能效核 (E-Core) 分簇累计 Tick 快照
typedef struct {
    uint32_t p_core_count;
    uint32_t e_core_count;
    uint64_t p_active_ticks;
    uint64_t p_total_ticks;
    uint64_t e_active_ticks;
    uint64_t e_total_ticks;
    bool supported;
} omni_cpu_cluster_ticks_t;

/// 读取 Apple Silicon 性能核与能效核分簇累计 Tick 快照（非异构架构安全返回 supported = false）
omni_cpu_cluster_ticks_t omni_read_cpu_cluster_ticks(void);

/// 根据前后两次分簇 Tick 快照计算 P-Core 与 E-Core 利用率百分比（0.0 ~ 100.0）
bool omni_compute_cpu_cluster_usage_percent(
    omni_cpu_cluster_ticks_t prev,
    omni_cpu_cluster_ticks_t curr,
    double *out_p_percent,
    double *out_e_percent
);

/// 磁盘空间与累计 I/O 字节快照（statfs 避开 CacheDelete 日志 + IOBlockStorageDriver 统计）
typedef struct {
    uint64_t total_bytes;
    uint64_t available_bytes;
    uint64_t read_bytes_total;
    uint64_t write_bytes_total;
    bool space_supported;
    bool io_supported;
} omni_disk_snapshot_t;

/// Apple Silicon 显示协处理器 (DCP) swap 累计帧数快照（按显示控制器分组统计，防多屏叠加翻倍）
typedef struct {
    uint64_t group_counts[6];
    uint32_t group_count;
    bool supported;
} omni_display_swap_counters_t;

/// 读取所有逻辑核心的 CPU 累计 Tick 与 1/5/15 分钟系统平均负载
omni_cpu_ticks_t omni_read_cpu_ticks(void);

/// 根据前后两次 CPU Tick 快照计算总利用率、用户态与内核态占比（0.0 ~ 100.0）
bool omni_compute_cpu_usage_percent(
    omni_cpu_ticks_t prev,
    omni_cpu_ticks_t curr,
    double *out_total_percent,
    double *out_user_percent,
    double *out_system_percent
);

/// 将 kern.memorystatus_level (可用比例 0~100) 转换为内存压力百分比 (0~100)；范围外诚实返回 false
bool omni_compute_memory_pressure_percent(int32_t raw_available_level, int32_t *out_percent);

/// 读取内存分项占用、交换空间与内核内存压力等级/百分比
omni_memory_snapshot_t omni_read_memory_snapshot(void);

/// 读取系统 GPU 忙碌度百分比
omni_gpu_snapshot_t omni_read_gpu_utilization(void);

/// 读取 CPU/GPU/SoC 温度及风扇转速（读不到保持 false，绝不捏造）
omni_thermal_snapshot_t omni_read_thermal_snapshot(void);

/// 读取根卷容量与物理块设备累计读写字节数
omni_disk_snapshot_t omni_read_disk_snapshot(void);

/// 读取 Apple Silicon DCP 各显示管线累计 swap 帧计数器（不支持的机型或架构返回 supported = false）
omni_display_swap_counters_t omni_read_display_swap_counters(void);

/// 根据前后两次 DCP swap 计数器与间隔秒数计算当前活跃屏幕刷新帧率 FPS（多屏取单屏最大值）
bool omni_compute_display_fps(
    omni_display_swap_counters_t prev,
    omni_display_swap_counters_t curr,
    double elapsed_seconds,
    double *out_fps
);

#ifdef __cplusplus
}
#endif

#endif /* OMNI_HARDWARE_BRIDGE_H */
