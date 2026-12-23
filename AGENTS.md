# 项目提交约定

本仓库所有后续 Git 提交的标题和正文都使用中文，包括合并、回退和自动化生成的提交说明。代码标识符、路径、命令和专有名词保留原文。

# 客户端平台与同步改动

- Apple 原生端（`IMApp`：iOS / iPadOS / macOS）、Android Jetpack Compose 原生端（`compose-im/`）、Flutter 客户端（`flutter-im/`）与 Web 管理后台（`IMAdminWeb/`）均纳入维护范围。各客户端按服务端二进制/HTTP 协议直接接入，不依赖跨语言业务运行时或 C ABI 桥接。
- 新增或调整通用功能、修复共性问题、变更通信合同或业务规则时，必须在同一任务中同步修改并验证各客户端与服务端，保持认证、双轨同步、本地持久化、搜索、消息、媒体资源与实时音视频通话行为一致。
- 平台特有改动须检查其他端是否受影响。若某端尚无对应实现或无法完成验证，交付时须列明该端的缺口、原因和待办事项。
- `IMCore` 和 `Protocol/` 定义客户端与服务端共享的领域规则和通信合同。平台支持以实际应用构建、运行和验收为准。

# Android SDK 设计

按[Android 实施方案](docs/proposals/android-native-libraries.md)先复刻独立库，再对齐 Kotlin SDK，完成 SDK 验收后再对齐界面与交互，最后执行跨端回归，补齐缺失功能与能力并复测。三端对齐通信合同、业务语义和可观察结果。Android 按 Kotlin 惯例和平台生命周期设计 API、并发模型与模块边界，不强制照搬 Swift 实现。

# Android Compose 开发指南

以 iOS 项目为界面与交互参考，保持信息层级、视觉风格、操作流程与反馈一致。组件、状态管理、导航和系统交互遵循 Jetpack Compose 与 Android 平台惯例，无需逐一映射 SwiftUI 视图或手势。

开发或审查 `compose-im/` 中的 Jetpack Compose 代码时，遵循 Jetpack Compose 状态管理、重组边界与性能最佳实践。
