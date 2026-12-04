# 按功能组织代码和公开入口

状态为已接受，补充 [ADR-0001](0001-serial-stack-direction.md)、[ADR-0008](0008-session-owned-communication.md) 和 [ADR-0009](0009-protocol-library-unified-source.md)。

同一功能的领域规则、应用用例和界面集中在 `lib/features/<feature>/`。功能按需设立 `domain`、`application`、`presentation` 目录。领域层保存数据结构和计算规则，应用层组织文件、后台计算和状态，展示层实现界面与用户操作。外部调用方使用功能根目录的同名入口 `<feature>.dart`。同时被其他功能用于业务处理和页面装配的功能，可以用 `<feature>_page.dart` 单独公开界面入口。共享算法或平台能力收敛到 `lib/shared/`，由功能单向引用。

工具箱作为首个迁移模块。用于工具箱、会话发送和解析协议的 CRC 计算与参数放在 `lib/shared/checksum/`。工具箱和 CH34x 通过功能入口接入页模块注册。协议功能公开协议库、协议模型和 Lua 运行接口，协议编辑页单独装配。接口通信工作台通过协议功能读取已保存协议，继续拥有连接和在该连接上启动的协议任务。

应用窗口、页模块注册和更新流程归入 `lib/app/`。共享设计系统、平台适配以及协议任务与通信共同使用的传输契约位于 `lib/shared/`。生成的 Windows 和 Ghostty 原生绑定保留生成器与原生资产所使用的路径。

依赖回归检查覆盖包 URI 和相对 URI，限制对其他功能内部文件的引用，阻止同一功能中的领域层和应用层反向依赖展示层。测试文件可以引用被验证的内部实现。
