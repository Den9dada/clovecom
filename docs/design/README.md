# CloveCOM 桌面设计

- [工作台设计规范](../../DESIGN.md) 说明 Fluent 2 组件、排版和布局。主题与通用控件位于 [lib/shared/fluent](../../lib/shared/fluent/)。
- [ADR-0012](../adr/0012-winc-theme-architecture.md) 记录 Winc 主题与自定义配色约定。
- [ADR-0008](../adr/0008-session-owned-communication.md) 定义会话与连接的归属。[双模式设计](session-dual-mode.md) 说明调试与终端模式的行为。

## 生成桌面预览

在仓库根目录运行以下命令，生成接口通信、工具箱、CH34x 调试和协议编辑四个页面的截图。

```powershell
flutter test --dart-define=GUI_SCREENSHOTS=true test/desktop_gui_preview_test.dart
```

图片输出到 `build/gui-screenshots/`，无需提交。预览使用 1440 × 900 的组件测试视口。窗口材质和高 DPI 表现需在 Windows 桌面应用中核验。
