import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../shared/design_system/widgets/ds_toast.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/toolbox_file_pool.dart';

/// 工具箱文件型工具的统一壳层深模块。
///
/// 内聚跨工具样板，且**不再**处理单工具拖拽（拖拽已收拢至 `ToolboxView` 全局处理）：
/// - `AutomaticKeepAliveClientMixin` 保活；
/// - `ChangeNotifierProvider` 生命周期托管；
/// - `StatusBarService.updateToolboxStatus` 自动同步；
/// - 向 `ToolboxFilePool` 注册本工具的定向导入处理器（按 `toolId` 严格隔离）；
/// - 统一 `DsToast` 错误汇报，并将按钮导入的文件同步记入右侧文件列表。
class ToolboxToolShell<T extends ChangeNotifier> extends StatefulWidget {
  const ToolboxToolShell({
    super.key,
    required this.toolId,
    required this.toolTitle,
    required this.createViewModel,
    required this.buildStatus,
    required this.onImportPaths,
    required this.builder,
    this.allowedExtensions,
    this.errorOf,
  });

  final String toolId;
  final String toolTitle;
  final T Function() createViewModel;
  final StatusBarInfo Function(BuildContext context, T viewModel) buildStatus;
  final Future<void> Function(T viewModel, List<String> paths) onImportPaths;
  final Widget Function(
    BuildContext context,
    T viewModel,
    Future<void> Function(List<String> paths) importPaths,
    VoidCallback showError,
  )
  builder;

  /// 允许导入的小写扩展名（含点号，例如 `['.bin']`）；为 `null` 时接受任意文件。
  final List<String>? allowedExtensions;
  final String? Function(T viewModel)? errorOf;

  @override
  State<ToolboxToolShell<T>> createState() => _ToolboxToolShellState<T>();
}

class _ToolboxToolShellState<T extends ChangeNotifier>
    extends State<ToolboxToolShell<T>>
    with AutomaticKeepAliveClientMixin {
  late final T _viewModel = widget.createViewModel();
  ToolboxFilePool? _attachedPool;
  VoidCallback? _unregisterHandler;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_updateStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateStatus());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pool = context.read<ToolboxFilePool?>();
    if (!identical(pool, _attachedPool)) {
      _unregisterHandler?.call();
      _unregisterHandler = null;
      _attachedPool = pool;
      if (pool != null) {
        _unregisterHandler = pool.registerTool(
          ToolboxToolImportHandler(
            toolId: widget.toolId,
            toolTitle: widget.toolTitle,
            allowedExtensions: widget.allowedExtensions,
            onImportPaths: (paths) => widget.onImportPaths(_viewModel, paths),
            onAfterImport: _showError,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _unregisterHandler?.call();
    _unregisterHandler = null;
    _attachedPool = null;
    _viewModel.removeListener(_updateStatus);
    _viewModel.dispose();
    super.dispose();
  }

  void _updateStatus() {
    if (!mounted) return;
    context.read<StatusBarService?>()?.updateToolboxStatus(
      widget.toolId,
      widget.buildStatus(context, _viewModel),
    );
  }

  void _showError() {
    if (!mounted) return;
    final error = widget.errorOf?.call(_viewModel);
    if (error == null || error.isEmpty) return;
    showDsToast(error, kind: DsToastKind.error);
  }

  Future<void> _importAndRecord(List<String> paths) async {
    if (paths.isEmpty) return;
    _attachedPool?.addPaths(paths);
    await widget.onImportPaths(_viewModel, paths);
    if (mounted) _showError();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ChangeNotifierProvider<T>.value(
      value: _viewModel,
      child: widget.builder(context, _viewModel, _importAndRecord, _showError),
    );
  }
}
