# CloveCOM 代码审查标准

供 Review 阶段核查需要人工/语义判断的工程质量准则；机械性依赖边界与禁用模式由 `test/architecture/feature_dependencies_test.dart` 自动守卫，本文件不重复罗列。

## 异步资源与 Zone 生命周期

- **应用级单例持有的 `Timer`、`ReceivePort`、`Isolate` 须在 `Zone.root` 中调度，并按引用计数在最后一个使用者关闭时主动释放**，禁止把跨生命周期资源绑定在临时 `Zone`（如 `testWidgets` 的 FakeAsync Zone）中。
- **`Isolate.run` 回调须定义为顶层函数或 `static` 方法**，避免实例方法闭包隐式捕获 `this` 而把 `Future`/`ReceivePort`/Controller 带入不可跨 Isolate 传递的图。

## 交互与渲染物理不变量

- **滚动条与拖拽交互**：拖拽滑块期间，滑块位置须以单一真相源 1:1 紧跟指针（禁用位置隐式动画与拖拽态 `maxScrollExtent` 估算反拉）；样式过渡动画仅作用于粗细、颜色与透明度。
- **浮层与下拉框**：涉及指针、拖拽、滚动或浮层的改动，须附带物理行为不变量回归测试（拖拽位置误差、持续流首帧防闪跳、二次点击触发区收回、窄触发区自动拓宽防截断）。
- **软件渲染降级一致性**：新增高频自绘渐变、高斯阴影、过渡动画或原生窗口材质时，须经 `tokens.softwareRendering`（`shadowsOrNull` / `motionDuration` / 不透明背景回退）提供纯 CPU 降级路径。

## 包体与运行时内存

- **禁止全量物化稀疏或大文件镜像**：大二进制编辑/拼接/校验统一经只读 `ByteSource` 接缝、流式分块或增量累加器处理；跨 Isolate 大载荷传输优先使用 `TransferableTypedData`。
- **页模块与日志有界化**：多页容器优先复用 `PageModuleHost` 按需惰性挂载；长期运行的控制台/任务日志须同时约束条数与估算字节预算（`BoundedLogBuffer`）。

## 测试夹具导航

- 通信会话与运行时单元测试优先复用 `test/support/communication_transports.dart` 的 `RecordingTransport` 与 `add(runtime, id)`，避免手写重复连接构造代码。
