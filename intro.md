# v2rayNG 技术栈与代码架构

## 项目概述

v2rayNG 是一个 Android 端 V2Ray/Xray 客户端，支持 [Xray Core](https://github.com/XTLS/Xray-core) 和 [v2fly Core](https://github.com/v2fly/v2ray-core)。应用以 Kotlin 编写，通过 Go Mobile 编译的原生库 (`libv2ray`) 驱动代理核心，支持 VPN 全局代理与仅代理两种运行模式。

- 包名：`com.v2ray.ang`
- 最低支持：Android 7.0 (API 24)
- 目标 SDK：Android 15 (API 37)

## 技术栈

| 层面 | 技术 | 说明 |
|------|------|------|
| 语言 | Kotlin 2.3.21 | 全项目使用 Kotlin，编译目标 JVM 17 |
| 构建 | Gradle 9.2.1 + Version Catalog | `libs.versions.toml` 统一管理依赖版本 |
| 代理核心 | Go → AAR (Go Mobile) | 由外部项目 `AndroidLibXrayLite` 编译为原生库 `libv2ray` |
| VPN 隧道 | C → .so (`hev-socks5-tunnel`) | 通过 NDK 编译为 .so，JNI 加载到同进程，以 pthread 线程运行 |
| 数据存储 | Tencent MMKV | 替代 SharedPreferences 的高性能 KV 存储 |
| JSON | Gson | 配置序列化/反序列化 |
| HTTP | OkHttp 5 | 网络请求（订阅更新、延迟测试、版本检查） |
| 异步 | Kotlin Coroutines | 全局使用 `viewModelScope` + `Dispatchers.IO` |
| 后台任务 | AndroidX WorkManager | 订阅定时更新、版本检查等（多进程模式） |
| UI | Material Design + ViewBinding | XML 布局 + ViewBinding 绑定 |
| 二维码 | ZXing | 扫描/生成服务器配置二维码 |

### 关键依赖概览

- **AndroidX 全家桶**：Core KTX、AppCompat、Activity、ConstraintLayout、Fragment、Lifecycle (ViewModel + LiveData)、ViewPager2、RecyclerView、Preference、SwipeRefreshLayout、MultiDex
- **UI 增强**：Toasty (自定义 Toast)、EditorKit (代码/配置编辑器)、FlexboxLayout、Quickie (快捷方式 Intent 处理)
- **测试**：JUnit 4、AndroidX Test、Mockito

## 顶级项目结构

```
v2rayNG/
├── V2rayNG/                      # Android 应用主模块
│   ├── app/
│   │   ├── build.gradle.kts      # 应用构建配置（flavor、ABI split、依赖）
│   │   ├── src/main/
│   │   │   ├── AndroidManifest.xml
│   │   │   ├── java/com/v2ray/ang/   # 全部 Kotlin 源码
│   │   │   ├── res/                  # 资源（布局/图片/多语言/XML配置）
│   │   │   └── assets/               # 预置资源（路由模板、geo 数据索引）
│   │   ├── src/test/             # 单元测试
│   │   ├── src/dev/ / fdroid/ / pre_release/  # 不同 flavor 资源覆盖
│   ├── gradle/                   # Gradle Wrapper
│   ├── build.gradle.kts          # 项目级构建
│   ├── settings.gradle.kts       # 模块与仓库配置
│   └── gradle/libs.versions.toml # 版本目录
├── AndroidLibXrayLite/           # Go 核心编译项目（独立仓库，编译为 AAR）
├── hev-socks5-tunnel/            # C 语言 SOCKS5-TUN 隧道（NDK 编译为 .so，JNI 加载）
├── fastlane/                     # 应用商店元数据
└── compile-hevtun.sh             # 编译 hev-socks5-tunnel 的脚本
```

## 源码包结构（`com.v2ray.ang`）

```
com.v2ray.ang/
├── AngApplication.kt             # Application 入口
├── AppConfig.kt                  # 全局常量和配置键定义
│
├── contracts/                    # ── 接口契约层 ──
│   ├── ServiceControl.kt         #    服务控制接口（start/stop/vpnProtect）
│   ├── Tun2SocksControl.kt       #    Tun2Socks 隧道控制接口
│   ├── BaseAdapterListener.kt    #    RecyclerView 通用监听
│   └── MainAdapterListener.kt   #    主列表操作监听
│
├── core/                         # ── 核心引擎层 ──
│   ├── CoreServiceManager.kt     #    服务生命周期管理（启动/停止/消息路由）
│   ├── CoreNativeManager.kt      #    Go 原生库 Libv2ray 的 Kotlin 封装
│   ├── CoreConfigManager.kt      #    V2Ray 配置 JSON 构建（~1000行核心逻辑）
│   ├── CoreConfigContextBuilder.kt #  运行时配置上下文构建
│   └── CoreOutboundBuilder.kt    #    出站配置构建
│
├── service/                      # ── Android Service 层 ──
│   ├── CoreVpnService.kt         #    VPN 模式服务（继承 VpnService，创建 TUN 设备）
│   ├── CoreProxyOnlyService.kt   #    仅代理模式服务（SOCKS/HTTP 代理，无 VPN）
│   ├── CoreTestService.kt        #    延迟测试服务
│   ├── DialerNativeService.kt    #    原生浏览器拨号器
│   ├── DialerWebviewService.kt   #    WebView 浏览器拨号器
│   ├── ProcessService.kt         #    外部进程管理（通用工具，本场景实际未使用）
│   ├── QSTileService.kt          #    快捷设置磁贴
│   ├── RealPingWorkerService.kt  #    真实延迟测试 Worker
│   └── TProxyService.kt          #    透明代理相关
│
├── ui/                           # ── 界面层（Activities + Adapters）──
│   ├── MainActivity.kt           #    主界面：服务器列表、测速、启停
│   ├── ServerActivity.kt         #    服务器添加/编辑（各协议）
│   ├── ServerCustomConfigActivity.kt  # 自定义 JSON 配置编辑器
│   ├── ServerGroupActivity.kt    #    服务器分组管理
│   ├── ServerProxyChainActivity.kt   # 代理链设置
│   ├── SettingsActivity.kt       #    全局设置
│   ├── PerAppProxyActivity.kt    #    分应用代理设置
│   ├── AppPickerActivity.kt      #    应用选择器
│   ├── RoutingSettingActivity.kt #    路由规则列表
│   ├── RoutingEditActivity.kt    #    路由规则编辑
│   ├── SubSettingActivity.kt     #    订阅列表
│   ├── SubEditActivity.kt        #    订阅编辑/添加
│   ├── ScannerActivity.kt        #    二维码扫描导入
│   ├── LogcatActivity.kt         #    实时日志
│   ├── CheckUpdateActivity.kt    #    版本检查
│   ├── BackupActivity.kt         #    备份/恢复
│   ├── AboutActivity.kt          #    关于
│   ├── UserAssetActivity.kt      #    geoip/geosite 资源文件管理
│   ├── UserAssetUrlActivity.kt   #    资源文件 URL 编辑
│   ├── ScStartActivity.kt        #    快捷方式：启动代理
│   ├── ScStopActivity.kt         #    快捷方式：停止代理
│   ├── ScSwitchActivity.kt       #    快捷方式：切换代理
│   ├── ScScannerActivity.kt      #    快捷方式：扫描二维码
│   ├── TaskerActivity.kt         #    Tasker 自动化集成
│   ├── UrlSchemeActivity.kt      #    URL Scheme 处理（外部调用入口）
│   ├── BaseActivity.kt           #    Activity 基类
│   ├── BaseFragment.kt           #    Fragment 基类
│   └── *Adapter.kt / *RecyclerAdapter.kt   # RecyclerView 适配器
│
├── viewmodel/                    # ── ViewModel 层 ──
│   ├── MainViewModel.kt          #    主界面状态管理（服务器列表、延迟测试）
│   ├── SubscriptionsViewModel.kt #    订阅管理
│   ├── PerAppProxyViewModel.kt   #    分应用代理
│   ├── LogcatViewModel.kt        #    日志视图
│   ├── RoutingSettingsViewModel.kt #  路由设置
│   └── UserAssetViewModel.kt     #    资源文件管理
│
├── handler/                      # ── 业务逻辑处理器 ──
│   ├── AngConfigManager.kt       #    配置导入/导出/分享/解析
│   ├── MmkvManager.kt            #    MMKV 数据存取封装
│   ├── SettingsManager.kt        #    偏好设置读写、夜间模式
│   ├── SettingsChangeManager.kt  #    设置变更监听与联动
│   ├── NotificationManager.kt    #    通知栏管理
│   ├── SpeedtestManager.kt       #    延迟测试执行
│   ├── SubscriptionUpdater.kt    #    订阅自动更新（WorkManager 调度）
│   ├── UpdateCheckerManager.kt   #    版本检查
│   └── WebDavManager.kt          #    WebDAV 远程备份同步
│
├── dto/                          # ── 数据传输对象 ──
│   ├── V2rayConfig.kt            #    V2Ray 完整配置 JSON 数据类（~524行）
│   ├── CoreConfigContext.kt      #    运行时配置上下文
│   ├── ConfigResult.kt           #    配置构建结果
│   ├── VmessQRCode.kt            #    VMess 二维码数据结构
│   ├── CheckUpdateResult.kt      #    版本检查结果
│   ├── IPAPIInfo.kt              #    IP 归属地查询
│   ├── OutboundTrafficStat.kt    #    出站流量统计
│   ├── GroupMapItem.kt           #    分组映射
│   └── entities/                 #    实体子包
│       ├── ProfileItem.kt        #      服务器配置文件实体
│       ├── SubscriptionItem.kt   #      订阅实体
│       ├── SubscriptionCache.kt  #      订阅缓存
│       ├── ServersCache.kt       #      服务器列表缓存
│       ├── RulesetItem.kt        #      路由规则集
│       ├── AssetUrlItem.kt       #      资源文件 URL
│       ├── AssetUrlCache.kt      #      资源文件缓存
│       ├── WebDavConfig.kt       #      WebDAV 配置
│       └── ServerAffiliationInfo.kt  #  服务器归属信息
│
├── fmt/                          # ── 协议格式解析器 ──
│   ├── FmtBase.kt                #    解析器基类/公共逻辑
│   ├── VmessFmt.kt               #    vmess:// 协议解析/生成
│   ├── VlessFmt.kt               #    vless:// 协议解析/生成
│   ├── TrojanFmt.kt              #    trojan:// 协议解析/生成
│   ├── ShadowsocksFmt.kt         #    ss:// 协议解析/生成
│   ├── SocksFmt.kt               #    socks:// 协议解析/生成
│   ├── Hysteria2Fmt.kt           #    hysteria2:///hy2:// 协议解析/生成
│   ├── WireguardFmt.kt           #    wireguard:// 协议解析/生成
│   └── CustomFmt.kt              #    自定义配置处理
│
├── enums/                        # ── 枚举类型 ──
│   ├── EConfigType.kt            #    配置类型（VMESS/VLESS/SOCKS/...）
│   ├── CoreResolvedType.kt       #    核心解析类型
│   ├── NetworkType.kt            #    网络传输类型（TCP/KCP/WS/QUIC/gRPC）
│   ├── RoutingType.kt            #    路由策略类型
│   ├── Language.kt               #    语言
│   ├── PermissionType.kt         #    权限类型
│   ├── BalancerStrategyType.kt   #    负载均衡策略
│   ├── VpnInterfaceAddressConfig.kt # VPN 接口地址配置
│   └── NotificationChannelType.kt   # 通知渠道类型
│
├── receiver/                     # ── 广播接收器 ──
│   ├── BootReceiver.kt           #    开机自启
│   ├── TaskerReceiver.kt         #    Tasker 自动化触发
│   └── WidgetProvider.kt         #    桌面小部件
│
├── extension/                    # ── Kotlin 扩展函数 ──
│   └── _Ext.kt                   #    通用扩展（isComplexType、toast 等）
│
├── helper/                       # ── UI 辅助工具 ──
│   ├── QRCodeScannerHelper.kt    #    二维码扫描辅助
│   ├── FileChooserHelper.kt      #    文件选择器
│   ├── PermissionHelper.kt       #    权限请求封装
│   ├── MmkvPreferenceDataStore.kt #   MMKV 作为 Preference DataStore
│   ├── ItemTouchHelperAdapter.kt #    拖拽排序/滑动删除
│   └── SimpleItemTouchHelperCallback.kt
│
└── util/                         # ── 通用工具类 ──
    ├── Utils.kt                  #    通用工具函数
    ├── HttpUtil.kt               #    HTTP 请求封装
    ├── JsonUtil.kt               #    JSON 工具
    ├── LogUtil.kt                #    日志工具
    ├── MessageUtil.kt            #    跨进程消息通信
    ├── AppManagerUtil.kt         #    应用列表管理
    ├── PackageUidResolver.kt     #    UID 解析
    ├── QRCodeDecoder.kt          #    二维码解码/生成
    ├── ZipUtil.kt                #    ZIP 压缩解压
    ├── NotificationHelper.kt     #    通知构建辅助
    └── MyContextWrapper.kt        #    Context 包装（语言切换）
```

## 多进程架构

应用采用三进程设计，隔离不同职责以提升稳定性和后台存活能力：

| 进程 | 进程名 | 职责 |
|------|--------|------|
| 主进程 | `com.v2ray.ang` | UI、配置管理、设置、订阅更新调度 |
| 守护进程 | `com.v2ray.ang:RunSoLibV2RayDaemon` | VPN 服务、代理服务、核心引擎、Widget、QuickSettings 磁贴 |
| 后台进程 | `com.v2ray.ang:bg` | WorkManager 远程执行（订阅更新、版本检查等后台任务） |

跨进程通信主要通过：
- **显式 Intent 广播**：携带 `MSG_*` 常量作为操作码（`MessageUtil.sendMsg2Service`）
- **MMKV 多进程模式**：共享数据存取

## 核心运行流程

### 启动流程

```
用户点击启动
    │
    ▼
MainViewModel / Widget / Tasker / QSTile
    │
    ▼
CoreServiceManager.startVService(context)
    ├── 从 MMKV 读取当前选中的服务器配置
    ├── 校验配置有效性
    ├── 判断运行模式（VPN 或 仅代理）
    │
    ├── VPN 模式 ───────────────┐
    │   ContextCompat           │
    │   .startForegroundService │
    │   (CoreVpnService)        │
    │       │                   │
    │       ├── VpnService      │
    │       │   .establish()    │  ← 创建 TUN 设备
    │       │                   │
    │       ├── TProxyService   │
    │       │   .startTun2Socks()│  ← JNI 调用 hev-socks5-tunnel .so
    │       │                   │      TProxyStartService(config, tunFd)
    │       │                   │      → pthread_create 隧道线程
    │       │                   │
    │       └── CoreServiceManager
    │           .startCoreLoop()│  ← 启动 Go 核心
    │               │           │
    │               ▼           │
    │       CoreController      │
    │       .startCore(config)  │  ← 传入生成的 JSON 配置
    │       coreController      │     代理 SOCKS 入站
    │       .isRunning = true   │
    │
    ├── 仅代理模式 ─────────────┘
    │   ContextCompat
    │   .startForegroundService
    │   (CoreProxyOnlyService)
    │       │
    │       └── 同上，但无 TUN 设备
    │          仅启动 SOCKS5 (10808) + DNS (10853) 入站
    │          应用需自行配置代理
```

### 停止流程

```
用户点击停止
    │
    ▼
CoreServiceManager.stopVService(context)
    │
    ├── MessageUtil.sendMsg2Service(MSG_STATE_STOP)
    │       │
    │       ▼
    │   CoreVpnService / CoreProxyOnlyService
    │       │
    │       ├── coreController.stopCore()
    │       ├── ProcessService.stopProcess()  (VPN 模式)
    │       └── stopSelf()
```

## 双模式运行

### VPN 模式 (`CoreVpnService`)

- 继承 Android `VpnService`，创建 TUN 虚拟网卡
- 通过 `VpnService.Builder.addDnsServer()` 配置 VPN DNS
- 通过 `VpnService.Builder.addRoute()` 配置路由策略（全局 / 绕过局域网 / 自定义）
- 通过 JNI 调用 `TProxyStartService` 将 TUN fd 传入 `hev-socks5-tunnel` 的 pthread 线程，由它将 IP 层流量转为 SOCKS5 连接
- 底层 `libv2ray` 核心监听本地 SOCKS5 端口处理代理逻辑
- `vpnProtect()` 保护核心的出站 Socket 不被 VPN 自身拦截

### 仅代理模式 (`CoreProxyOnlyService`)

- 不创建 TUN 设备，无 VPN 权限要求
- 仅启动本地 SOCKS5 代理（默认端口 10808）和 DNS 代理（端口 10853）
- 适用于系统已配置代理、或与其他代理应用配合的场景
- `vpnProtect()` 返回 `true`（无操作）

## AndroidLibXrayLite — Go 原生核心胶水层

### 它是什么

`AndroidLibXrayLite` 是一个 **Go 语言胶水项目**。它的上游依赖是完整的 [Xray-core](https://github.com/XTLS/xray-core)（Go 模块 `github.com/xtls/xray-core`），通过 [Go Mobile](https://github.com/golang/go/wiki/Mobile) (`gomobile bind`) 将 Xray-core 编译成一个 Android 原生共享库（.so），打包为 AAR/JAR 供 Kotlin 层直接调用。

换句话说：**Xray-core 原本是一个独立可执行进程，AndroidLibXrayLite 将它改为一个嵌入式库**——不需要 forking 子进程、不需要 `exec`，代理核心直接运行在 Android 应用的 `:RunSoLibV2RayDaemon` 进程内部。

### 关键源码

项目仅有 **两个 Go 源文件**，入口清晰：

```
AndroidLibXrayLite/
├── go.mod                    # 依赖：github.com/xtls/xray-core + golang.org/x/mobile
├── libv2ray_main.go          # 核心控制器：CoreController、initEnv、StartLoop、StopLoop、流量统计、延迟测量
├── libv2ray_android.go       # ProcessFinder 接口：将 Android 的 UID 查找能力注入 Xray 路由
├── gen_assets.sh             # 下载最新的 geoip.dat / geosite.dat 等资源文件
└── assets/                   # 预置的 geoip/geosite 数据文件
```

### 核心 API（Kotlin 层通过 JNI/Go Mobile 直接调用的函数）

| Go 函数 / 方法 | Kotlin 对应调用 | 作用 |
|---|---|---|
| `InitCoreEnv(envPath, key)` | `Libv2ray.initCoreEnv(assetPath, deviceId)` | 设置资源路径、XUDP 加密密钥，注册 Android Asset 文件系统 |
| `NewCoreController(cb)` | `CoreNativeManager.newCoreController(callback)` | 创建 `CoreController` 实例，绑定回调 |
| `CoreController.StartLoop(jsonConfig, tunFd)` | `coreController.startCore(config, tunFd)` | 解析 JSON 配置，启动 `xray-core` 实例 |
| `CoreController.StopLoop()` | `coreController.stopCore()` | 关闭 `xray-core` 实例，释放资源 |
| `CoreController.QueryStats(tag, dir)` | `coreController.queryStats(tag, dir)` | 查询单条出站的流量统计（上行/下行） |
| `CoreController.QueryAllOutboundTrafficStats()` | `coreController.queryAllOutboundTrafficStats()` | 批量查询所有出站流量并复位计数器 |
| `MeasureOutboundDelay(config, url)` | `Libv2ray.measureOutboundDelay(config, url)` | 用测试配置启动临时实例，测量到目标 URL 的延迟 |
| `CheckVersionX()` | `Libv2ray.checkVersionX()` | 返回库版本号 + Xray-core 版本号 |
| `ReconcileBrowserDialer(addr)` | `Libv2ray.reconcileBrowserDialer(addr)` | 更新浏览器拨号器地址 |
| `(*CoreController).RegisterProcessFinder(f)` | `coreController.registerProcessFinder(finder)` | 注入 Android 进程查找器（`FindProcessByConnection`），使 Xray 支持基于 UID 的分应用路由 |

### Kotlin ↔ Go 桥接架构

```
┌────────────────────────────────────────────────────┐
│  Kotlin 层 (CoreNativeManager.kt)                  │
│                                                    │
│  import go.Seq               ← Go Mobile 运行时    │
│  import libv2ray.Libv2ray     ← AndroidLibXrayLite  │
│  import libv2ray.CoreController                    │
│  import libv2ray.CoreCallbackHandler               │
│                                                    │
│  CoreNativeManager                                 │
│    ├── initCoreEnv()          → Libv2ray.initCoreEnv()
│    ├── newCoreController()    → Libv2ray.newCoreController()
│    ├── checkVersionX()        → Libv2ray.checkVersionX()
│    ├── measureOutboundDelay() → Libv2ray.measureOutboundDelay()
│    └── reconcileBrowserDialer() → Libv2ray.reconcileBrowserDialer()
│                                                    │
├────────────────────────────────────────────────────┤
│  Go 层 (AndroidLibXrayLite / libv2ray 包)           │
│                                                    │
│  InitCoreEnv()                ← 环境初始化          │
│    ├── os.Setenv("xray.location.asset", ...)       │
│    ├── os.Setenv("xray.xudp.basekey", ...)         │
│    └── 注册 Android Asset 文件读取器               │
│                                                    │
│  CoreController                                    │
│    ├── StartLoop(json, tunFd) ← 加载配置 → core.New → Start()
│    ├── StopLoop()             ← instance.Close()   │
│    ├── QueryStats() / QueryAllOutboundTrafficStats()│
│    ├── MeasureOutboundDelay() ← 临时实例 + HTTP GET│
│    └── RegisterProcessFinder() ← 注入 UID 查找     │
│                                                    │
├────────────────────────────────────────────────────┤
│  Xray-core (github.com/xtls/xray-core)             │
│                                                    │
│  完整的 V2Ray/Xray 代理引擎：                      │
│  ── 入站 (SOCKS/HTTP/TUN/DNS 等)                   │
│  ── 出站 (VMess/VLESS/Trojan/SS/WireGuard 等)      │
│  ── 路由 (geoip/geosite/分应用 UID)                │
│  ── 传输层 (TCP/mKCP/WebSocket/QUIC/gRPC 等)       │
│  ── 流量统计                                        │
└────────────────────────────────────────────────────┘
```

### 编译产物

```bash
# AndroidLibXrayLite 的构建指令（来自其 README.md）
gomobile init
go mod tidy -v
gomobile bind -v -androidapi 21 -ldflags="-s -w -checklinkname=0" ./
```

执行后在当前目录生成 `libv2ray.aar` 和 `libv2ray-sources.jar`，手动放入 `V2rayNG/app/libs/`，Android 项目通过 `implementation(fileTree(...))` 引入。

### 为什么这样做（而非 fork 子进程）

| 方案 | 优点 | 缺点 |
|------|------|------|
| **嵌入库（本项目采用）** | 同进程内存共享，无 IPC 开销；可直接调用 Go 函数；生命周期统一管理 | 需要 Go Mobile 编译链；Go 层崩溃会带崩宿主进程 |
| Fork 独立进程 | 隔离性好，崩溃不影响 UI | IPC 通信复杂；启动慢；内存占用更高 |

AndroidLibXrayLite 选择了前者——Xray-core 的完整功能被编译进 `.so`，由 Kotlin 层通过 JNI/Go Mobile 协议直接调用，所有入站/出站/路由逻辑都在同一个进程（`:RunSoLibV2RayDaemon`）内完成。

## 协议支持

通过 `fmt/` 包中的解析器，v2rayNG 支持以下协议的链接导入和手动配置：

| 协议 | Scheme | 解析器 |
|------|--------|--------|
| VMess | `vmess://` | `VmessFmt` |
| VLESS | `vless://` | `VlessFmt` |
| Trojan | `trojan://` | `TrojanFmt` |
| Shadowsocks | `ss://` | `ShadowsocksFmt` |
| SOCKS | `socks://` / `socks4://` / `socks5://` | `SocksFmt` |
| WireGuard | `wireguard://` | `WireguardFmt` |
| Hysteria2 | `hysteria2://` / `hy2://` | `Hysteria2Fmt` |
| 自定义 | — | `CustomFmt` (JSON 直接编辑) |

## 数据流

```
                        ┌──────────────────────────────────┐
                        │          Android App Layer        │
                        │                                  │
  UI ──▶ ViewModel ──▶ Handler ──▶ MMKV (持久化)          │
   │        │             │                                │
   │        │             └──▶ CoreServiceManager          │
   │        │                       │                      │
   │        │                       ├──▶ CoreConfigManager │
   │        │                       │     (构建 JSON 配置) │
   │        │                       │                      │
   │        │                       ▼                      │
   │        │                  CoreController              │
   │        │                  (Go 原生库)                  │
   │        │                       │                      │
   │        │              ┌────────┴────────┐             │
   │        │              ▼                  ▼             │
   │        │        SOCKS 入站          DNS 入站          │
   │        │        (:10808)            (:10853)          │
   │        │              ▲                                 │
   │        │              │ (SOCKS5 连接)                   │
   │        │    ┌─────────┴──────────┐                     │
   │        │    │  hev-socks5-tunnel │ (仅 VPN 模式)       │
   │        │    │  (C .so, JNI线程)   │                     │
   │        │    │        ▲           │                     │
   │        │    │   TUN fd (IP 流量)  │                     │
   │        │    └────────┬──────────┘                     │
   │        │             │                                │
   │        │    Android VpnService                        │
   │        │    (TUN 虚拟网卡)                             │
   │        │                                              │
   └────────┼──────────────────────────────────────────────┘
            │
     应用网络流量
```

## 构建变体

| Flavor | applicationId | 说明 |
|--------|---------------|------|
| `fdroid` | `com.v2ray.ang.fdroid` | F-Droid 分发版本（独立 versionCode 编码） |
| `playstore` | `com.v2ray.ang` | Google Play 分发版本 |

支持 4 种 ABI：`arm64-v8a`、`armeabi-v7a`、`x86_64`、`x86`。可通过项目属性 `ABI_FILTERS` 按需过滤。

## 架构特点总结

1. **分层清晰**：`ui → viewmodel → handler → core` 的标准 MVVM 分层，core 层再向下桥接 Go 原生库
2. **多进程隔离**：UI 与代理核心完全分离，核心崩溃不影响 UI，后台任务独立进程
3. **配置驱动**：所有代理逻辑由 `CoreConfigManager` 生成的 JSON 配置驱动，与 V2Ray/Xray 标准配置兼容
4. **协议可扩展**：`fmt/` + `handler/AngConfigManager` 实现协议解析策略模式，新增协议只需添加对应 `Fmt` 实现
5. **双模式灵活切换**：根据用户设置自动选择 VPN 全局代理或仅代理模式
6. **MMKV 替代 SharedPreferences**：高性能、多进程安全、无 UI 线程阻塞
