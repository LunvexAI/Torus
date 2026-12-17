#include "../../Sources/TorusHardwareBridge/include/OmniHardwareBridge.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
#ifdef __APPLE__
#include <sys/socket.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#endif

int main(void) {
    const int32_t up_running = 0x1 | 0x40;
    const int32_t loopback   = up_running | 0x8;

    // 1. 验证物理接口计数过滤规则
    assert(omni_is_counted_physical_interface("en0", up_running) == true);
    assert(omni_is_counted_physical_interface("en1", up_running) == true);
    assert(omni_is_counted_physical_interface("pdp_ip0", up_running) == true);
    assert(omni_is_counted_physical_interface("lo0", loopback) == false);
    assert(omni_is_counted_physical_interface("utun0", up_running) == false);
    assert(omni_is_counted_physical_interface("awdl0", up_running) == false);
    assert(omni_is_counted_physical_interface("bridge0", up_running) == false);

    // 2. 验证 DDC/CI Set VCP 7字节帧构造与 XOR 校验和
    uint8_t set_pkt[7] = {0};
    omni_ddc_build_set_vcp_packet(OMNI_DDC_VCP_BRIGHTNESS, 80, set_pkt);
    assert(set_pkt[0] == 0x51);
    assert(set_pkt[1] == 0x84);
    assert(set_pkt[2] == 0x03);
    assert(set_pkt[3] == 0x10);
    assert(set_pkt[4] == 0x00);
    assert(set_pkt[5] == 80);
    uint8_t expected_crc = 0x6E ^ 0x51 ^ 0x84 ^ 0x03 ^ 0x10 ^ 0x00 ^ 80;
    assert(set_pkt[6] == expected_crc);

    // 2b. 验证 DDC/CI Get VCP 5字节请求帧与 XOR 校验和
    uint8_t get_pkt[5] = {0};
    omni_ddc_build_get_vcp_packet(OMNI_DDC_VCP_VOLUME, get_pkt);
    assert(get_pkt[0] == 0x51);
    assert(get_pkt[1] == 0x82);
    assert(get_pkt[2] == 0x01);
    assert(get_pkt[3] == 0x62);
    assert(get_pkt[4] == (uint8_t)(0x6E ^ 0x51 ^ 0x82 ^ 0x01 ^ 0x62));

    // 3. 验证 DDC/CI Reply 报文解析与校验和防篡改
    uint8_t reply_pkt[11] = {
        0x6E, 0x88, 0x02, 0x00, 0x10, 0x00,
        0x00, 100,  // max = 100
        0x00, 65,   // current = 65
        0x00        // checksum placeholder
    };
    uint8_t reply_crc = 0x50;
    for (int i = 0; i < 10; ++i) {
        reply_crc ^= reply_pkt[i];
    }
    reply_pkt[10] = reply_crc;

    uint16_t cur = 0, max = 0;
    bool ok = omni_ddc_parse_reply_packet(reply_pkt, sizeof(reply_pkt), 0x10, &cur, &max);
    assert(ok == true);
    assert(cur == 65);
    assert(max == 100);

    // 篡改 1 字节后校验必须失败
    reply_pkt[9] = 66;
    assert(omni_ddc_parse_reply_packet(reply_pkt, sizeof(reply_pkt), 0x10, &cur, &max) == false);

    // 4. 验证多台外接显示器 DDC 身份匹配规则（vendor/model 必须一致，双非 0 serial 必须一致）
    assert(omni_ddc_display_identity_matches(0, 100, 1, 0, 100, 1) == false);
    assert(omni_ddc_display_identity_matches(0x1E6D, 0, 1, 0x1E6D, 0, 1) == false);
    assert(omni_ddc_display_identity_matches(0x1E6D, 0x5B11, 12345, 0x1E6D, 0x5B11, 12345) == true);
    assert(omni_ddc_display_identity_matches(0x1E6D, 0x5B11, 12345, 0x1E6D, 0x5B11, 67890) == false);
    assert(omni_ddc_display_identity_matches(0x1E6D, 0x5B11, 0, 0x1E6D, 0x5B11, 67890) == true);
    assert(omni_ddc_display_identity_matches(0x1E6D, 0x5B11, 12345, 0x1E6D, 0x5B11, 0) == true);

    // 5. 验证 CPU 利用率差值纯计算与回绕防护
    omni_cpu_ticks_t t0 = {100, 50, 850, 0, 8, 0.0, 0.0, 0.0, true};
    omni_cpu_ticks_t t1 = {300, 150, 1550, 0, 8, 1.0, 1.0, 1.0, true};
    double cpu_total = 0.0, cpu_user = 0.0, cpu_sys = 0.0;
    assert(omni_compute_cpu_usage_percent(t0, t1, &cpu_total, &cpu_user, &cpu_sys) == true);
    // deltas: user=200, sys=100, idle=700, total=1000 => user=20%, sys=10%, total=30%
    assert(cpu_user > 19.9 && cpu_user < 20.1);
    assert(cpu_sys > 9.9 && cpu_sys < 10.1);
    assert(cpu_total > 29.9 && cpu_total < 30.1);

    // 回绕与无效状态必须安全返回 false
    omni_cpu_ticks_t wrapped = {50, 50, 850, 0, 8, 0.0, 0.0, 0.0, true};
    assert(omni_compute_cpu_usage_percent(t0, wrapped, &cpu_total, &cpu_user, &cpu_sys) == false);
    omni_cpu_ticks_t invalid = {0};
    assert(omni_compute_cpu_usage_percent(invalid, t1, &cpu_total, &cpu_user, &cpu_sys) == false);

#ifdef __APPLE__
    // 6. 验证 macOS 本机 CPU / 内存 / 磁盘遥测读数基础契约
    omni_cpu_ticks_t live_cpu = omni_read_cpu_ticks();
    assert(live_cpu.success == true);
    assert(live_cpu.core_count > 0);

    omni_memory_snapshot_t mem = omni_read_memory_snapshot();
    assert(mem.success == true);
    assert(mem.total_bytes > 0);
    assert(mem.used_bytes <= mem.total_bytes);

    omni_disk_snapshot_t disk = omni_read_disk_snapshot();
    assert(disk.space_supported == true);
    assert(disk.total_bytes > 0);
    assert(disk.available_bytes <= disk.total_bytes);

    // 7. 验证合成 NET_RT_IFLIST2 缓冲区中穿插 56B RTM_NEWADDR 短消息不会截断物理网卡解析，且本机实测活跃物理接口数 > 0
    {
        uint8_t buf[1024];
        memset(buf, 0, sizeof(buf));
        size_t offset = 0;

        // (a) lo0 RTM_IFINFO2 (回环，应跳过)
        const char *lo_name = "lo0";
        size_t lo_msg_len = sizeof(struct if_msghdr2) + sizeof(struct sockaddr_dl);
        struct if_msghdr2 *lo_ifm = (struct if_msghdr2 *)(buf + offset);
        lo_ifm->ifm_msglen = (uint16_t)lo_msg_len;
        lo_ifm->ifm_version = RTM_VERSION;
        lo_ifm->ifm_type = RTM_IFINFO2;
        lo_ifm->ifm_flags = IFF_UP | IFF_RUNNING | IFF_LOOPBACK;
        lo_ifm->ifm_data.ifi_ibytes = 999999ULL;
        lo_ifm->ifm_data.ifi_obytes = 888888ULL;
        struct sockaddr_dl *lo_sdl = (struct sockaddr_dl *)(lo_ifm + 1);
        lo_sdl->sdl_len = sizeof(struct sockaddr_dl);
        lo_sdl->sdl_family = AF_LINK;
        lo_sdl->sdl_nlen = (uint8_t)strlen(lo_name);
        memcpy(lo_sdl->sdl_data, lo_name, lo_sdl->sdl_nlen);
        offset += lo_msg_len;

        // (b) 56 字节 RTM_NEWADDR 短消息 (< sizeof(struct if_msghdr))：绝对不能中断后续解析！
        size_t addr_msg_len = 56;
        struct ifa_msghdr *addr_ifm = (struct ifa_msghdr *)(buf + offset);
        addr_ifm->ifam_msglen = (uint16_t)addr_msg_len;
        addr_ifm->ifam_version = RTM_VERSION;
        addr_ifm->ifam_type = RTM_NEWADDR;
        offset += addr_msg_len;

        // (c) en1 RTM_IFINFO2 (物理活跃接口，携带 >4GiB 64 位字节数)
        const char *en_name = "en1";
        size_t en_msg_len = sizeof(struct if_msghdr2) + sizeof(struct sockaddr_dl);
        struct if_msghdr2 *en_ifm = (struct if_msghdr2 *)(buf + offset);
        en_ifm->ifm_msglen = (uint16_t)en_msg_len;
        en_ifm->ifm_version = RTM_VERSION;
        en_ifm->ifm_type = RTM_IFINFO2;
        en_ifm->ifm_flags = IFF_UP | IFF_RUNNING;
        en_ifm->ifm_data.ifi_ibytes = 5000000000ULL;
        en_ifm->ifm_data.ifi_obytes = 123456789ULL;
        struct sockaddr_dl *en_sdl = (struct sockaddr_dl *)(en_ifm + 1);
        en_sdl->sdl_len = sizeof(struct sockaddr_dl);
        en_sdl->sdl_family = AF_LINK;
        en_sdl->sdl_nlen = (uint8_t)strlen(en_name);
        memcpy(en_sdl->sdl_data, en_name, en_sdl->sdl_nlen);
        offset += en_msg_len;

        // (d) utun8 RTM_IFINFO2 (虚拟隧道，应跳过)
        const char *utun_name = "utun8";
        size_t utun_msg_len = sizeof(struct if_msghdr2) + sizeof(struct sockaddr_dl);
        struct if_msghdr2 *utun_ifm = (struct if_msghdr2 *)(buf + offset);
        utun_ifm->ifm_msglen = (uint16_t)utun_msg_len;
        utun_ifm->ifm_version = RTM_VERSION;
        utun_ifm->ifm_type = RTM_IFINFO2;
        utun_ifm->ifm_flags = IFF_UP | IFF_RUNNING;
        utun_ifm->ifm_data.ifi_ibytes = 777777ULL;
        utun_ifm->ifm_data.ifi_obytes = 666666ULL;
        struct sockaddr_dl *utun_sdl = (struct sockaddr_dl *)(utun_ifm + 1);
        utun_sdl->sdl_len = sizeof(struct sockaddr_dl);
        utun_sdl->sdl_family = AF_LINK;
        utun_sdl->sdl_nlen = (uint8_t)strlen(utun_name);
        memcpy(utun_sdl->sdl_data, utun_name, utun_sdl->sdl_nlen);
        offset += utun_msg_len;

        omni_net_counters64_t parsed = omni_parse_iflist2_buffer(buf, offset);
        assert(parsed.success == true);
        assert(parsed.active_physical_if_count == 1);
        assert(parsed.total_ibytes == 5000000000ULL);
        assert(parsed.total_obytes == 123456789ULL);

        omni_net_counters64_t live_net = omni_read_net_counters64();
        assert(live_net.success == true);
        assert(live_net.active_physical_if_count > 0);
    }
#endif

    // 8. 验证 Apple Silicon DCP 帧率差值计算与多屏不翻倍规则
    {
        omni_display_swap_counters_t c0 = {{1000, 0, 5000, 0, 0, 0}, 6, true};
        omni_display_swap_counters_t c1 = {{1060, 0, 5120, 0, 0, 0}, 6, true};
        double fps = 0.0;
        // 主屏 60Hz、外接屏 120Hz 时应取最大活跃屏幕 120.0，而非叠加为 180.0
        assert(omni_compute_display_fps(c0, c1, 1.0, &fps) == true);
        assert(fps > 119.9 && fps < 120.1);

        // 双屏均 60Hz 时应保持 60.0
        omni_display_swap_counters_t d1 = {{1060, 0, 5060, 0, 0, 0}, 6, true};
        assert(omni_compute_display_fps(c0, d1, 1.0, &fps) == true);
        assert(fps > 59.9 && fps < 60.1);

        // 不支持或时间间隔非法时必须诚实返回 false
        omni_display_swap_counters_t unsupported = {{0}, 6, false};
        assert(omni_compute_display_fps(unsupported, c1, 1.0, &fps) == false);
        assert(omni_compute_display_fps(c0, c1, 0.0, &fps) == false);
    }

    // 9. 验证内存压力百分比转换边界与失败关闭契约
    {
        int32_t pct = -1;
        assert(omni_compute_memory_pressure_percent(0, &pct) == true && pct == 100);
        assert(omni_compute_memory_pressure_percent(100, &pct) == true && pct == 0);
        assert(omni_compute_memory_pressure_percent(35, &pct) == true && pct == 65);
        assert(omni_compute_memory_pressure_percent(-1, &pct) == false);
        assert(omni_compute_memory_pressure_percent(101, &pct) == false);
        assert(omni_compute_memory_pressure_percent(50, NULL) == false);
    }

    // 10. 验证充电上限钳制与 SMC 只读/无硬件安全拒绝写入契约
    {
        assert(omni_smc_clamp_charge_limit_percent(0) == 50);
        assert(omni_smc_clamp_charge_limit_percent(49) == 50);
        assert(omni_smc_clamp_charge_limit_percent(80) == 80);
        assert(omni_smc_clamp_charge_limit_percent(100) == 100);
        assert(omni_smc_clamp_charge_limit_percent(140) == 100);

        omni_smc_charge_limit_status_t st = omni_smc_read_charge_limit();
        assert(st.hardware_limit_percent == -1 || (st.hardware_limit_percent >= 0 && st.hardware_limit_percent <= 100));
        if (!st.supported) {
            assert(st.backend_key[0] == '\0');
        }

        // 验证 CHTE 4 字节与 1 字节编解码及异常长度隔离
        uint8_t chte4[4] = {0xFF, 0xFF, 0xFF, 0xFF};
        omni_smc_chte_encode_payload(true, 4, chte4);
        assert(chte4[0] == 0x01 && chte4[1] == 0x00 && chte4[2] == 0x00 && chte4[3] == 0x00);
        assert(omni_smc_chte_is_inhibited(chte4, 4) == true);

        omni_smc_chte_encode_payload(false, 4, chte4);
        assert(chte4[0] == 0x00 && chte4[1] == 0x00 && chte4[2] == 0x00 && chte4[3] == 0x00);
        assert(omni_smc_chte_is_inhibited(chte4, 4) == false);

        uint8_t chte1[1] = {0x00};
        omni_smc_chte_encode_payload(true, 1, chte1);
        assert(chte1[0] == 0x01);
        assert(omni_smc_chte_is_inhibited(chte1, 1) == true);
        omni_smc_chte_encode_payload(false, 1, chte1);
        assert(chte1[0] == 0x00);
        assert(omni_smc_chte_is_inhibited(chte1, 1) == false);

        assert(omni_smc_chte_is_inhibited(NULL, 4) == false);
        assert(omni_smc_chte_is_inhibited(chte4, 0) == false);
        assert(omni_smc_chte_is_inhibited(chte4, 2) == false);
    }

    // 11. 验证 DDC/CI VCP 0x60 输入源切换指令帧与异或校验和
    {
        uint8_t input_pkt[7] = {0};
        omni_ddc_build_set_vcp_packet(OMNI_DDC_VCP_INPUT_SOURCE, 0x11, input_pkt); // HDMI 1
        assert(input_pkt[0] == 0x51);
        assert(input_pkt[1] == 0x84);
        assert(input_pkt[2] == 0x03);
        assert(input_pkt[3] == 0x60);
        assert(input_pkt[4] == 0x00);
        assert(input_pkt[5] == 0x11);
        uint8_t xor_sum = 0x6E;
        for (int i = 0; i < 6; i++) xor_sum ^= input_pkt[i];
        assert(input_pkt[6] == xor_sum);
    }

    // 12. 验证 Apple Silicon P/E 核分簇利用率纯计算、回绕防护及本机 Purgeable 内存契约
    {
        omni_cpu_cluster_ticks_t c0 = {4, 6, 100, 1000, 200, 1000, true};
        omni_cpu_cluster_ticks_t c1 = {4, 6, 500, 2000, 450, 2000, true};
        double p_pct = 0.0, e_pct = 0.0;
        assert(omni_compute_cpu_cluster_usage_percent(c0, c1, &p_pct, &e_pct) == true);
        assert(p_pct > 39.9 && p_pct < 40.1);
        assert(e_pct > 24.9 && e_pct < 25.1);

        omni_cpu_cluster_ticks_t bad_wrap = {4, 6, 50, 2000, 450, 2000, true};
        assert(omni_compute_cpu_cluster_usage_percent(c0, bad_wrap, &p_pct, &e_pct) == false);

#ifdef __APPLE__
        omni_cpu_cluster_ticks_t live_cluster = omni_read_cpu_cluster_ticks();
        if (live_cluster.supported) {
            assert(live_cluster.p_core_count > 0);
            assert(live_cluster.e_core_count > 0);
        }
        omni_memory_snapshot_t mem_p = omni_read_memory_snapshot();
        assert(mem_p.purgeable_bytes <= mem_p.total_bytes);
#endif
    }

    printf("[PASS] TorusHardwareBridge C Test Suite: all assertions passed.\n");
    return 0;
}
