import Foundation

/// Torus 硬件探针与系统控制桥接门面。
///
/// 按职责拆分于同目录下的扩展文件：
/// - `+InputSource.swift`: Carbon TIS 键盘输入法读取与 Caps Lock 大小写感知
/// - `+WiFi.swift`: CoreWLAN Wi-Fi 电源开关、附近网络扫描、互联网共享与链路参数
/// - `+NetworkVPN.swift`: SystemConfiguration VPN 服务状态、系统全局代理与路由/DNS
/// - `+Audio.swift`: CoreAudio HAL 输出/输入设备枚举与切换、AirPods 聆听模式控制
/// - `+BluetoothAndSystem.swift`: IOBluetooth 开关与配对设备、USB-C 拓扑名称、高能耗排行与音效反馈
public enum OmniSystemHardwareBridge {}
