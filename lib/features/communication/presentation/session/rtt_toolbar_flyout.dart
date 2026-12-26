import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart'
    show RttRuntimeAction, RttRuntimePatch, RttRuntimeSnapshot;
import 'package:clovecom_core/shared/transport/connection_definition.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/communication_sessions.dart';

/// 28px `SessionToolbar` 中的紧凑 RTT 运行时下拉胶囊与 `FluentFlyout` 浮层。
///
/// 专为窄分屏（`_kMinPaneWidth = 360px`）设计：工具栏中仅占用单枚 20px 高胶囊，
/// 点击后以独立 `OverlayEntry` 弹出 268px 浮层面板，收纳通道切换、T0–T15 虚拟终端过滤与目标控制。
class RttToolbarFlyoutButton extends StatefulWidget {
  const RttToolbarFlyoutButton({
    super.key,
    required this.session,
    required this.connection,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;

  @override
  State<RttToolbarFlyoutButton> createState() => _RttToolbarFlyoutButtonState();
}

class _RttToolbarFlyoutButtonState extends State<RttToolbarFlyoutButton> {
  final GlobalKey _anchorKey = GlobalKey();
  OverlayEntry? _entry;
  RttRuntimeSnapshot? _snapshot;
  bool _busy = false;

  RttInterfaceParams get _params => widget.connection.definition.rtt!;
  bool get _connected => !widget.connection.completelyClosed;

  RttRuntimeSnapshot get _effective =>
      _snapshot ??
      RttRuntimeSnapshot.fromMap(const {}, fallbackParams: _params);

  @override
  void initState() {
    super.initState();
    if (_connected) unawaited(_refreshRuntime());
  }

  @override
  void didUpdateWidget(covariant RttToolbarFlyoutButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.connection.completelyClosed !=
            widget.connection.completelyClosed ||
        oldWidget.session.id != widget.session.id) {
      if (_connected) {
        unawaited(_refreshRuntime());
      } else {
        _snapshot = null;
      }
      _entry?.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _closeFlyout();
    super.dispose();
  }

  Future<void> _refreshRuntime() async {
    try {
      final state = await widget.session.runtime.readConnectionRuntime(
        widget.session.id,
      );
      if (!mounted) return;
      setState(() {
        _snapshot = state == null
            ? null
            : RttRuntimeSnapshot.fromMap(state, fallbackParams: _params);
      });
      _entry?.markNeedsBuild();
    } catch (_) {}
  }

  Future<void> _patchRuntime(RttRuntimePatch patch) async {
    if (!_connected || _busy) return;
    setState(() => _busy = true);
    _entry?.markNeedsBuild();
    try {
      final next = await widget.session.runtime.writeConnectionRuntime(
        widget.session.id,
        patch.toMap(),
      );
      if (!mounted) return;
      setState(() {
        if (next != null) {
          _snapshot = RttRuntimeSnapshot.fromMap(next, fallbackParams: _params);
        }
        _busy = false;
      });
      _entry?.markNeedsBuild();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _entry?.markNeedsBuild();
      showFluentToast('RTT 控制失败：$error', kind: FluentToastKind.error);
    }
  }

  void _toggleFlyout() {
    if (_entry != null) {
      _closeFlyout();
      return;
    }
    if (_connected) unawaited(_refreshRuntime());
    final renderBox =
        _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox;
    final origin = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final triggerSize = renderBox.size;
    final screen = overlayBox.size;

    const flyoutWidth = 268.0;
    final left = origin.dx.clamp(8.0, (screen.width - flyoutWidth - 8.0).clamp(8.0, double.infinity));
    final top = (origin.dy + triggerSize.height + 4.0).clamp(
      8.0,
      (screen.height - 260.0).clamp(8.0, double.infinity),
    );

    _entry = OverlayEntry(
      builder: (overlayContext) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _closeFlyout(),
              onSecondaryTapDown: (_) => _closeFlyout(),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: flyoutWidth,
            child: _buildFlyoutCard(overlayContext),
          ),
        ],
      ),
    );
    overlay.insert(_entry!);
  }

  void _closeFlyout() {
    _entry?.remove();
    _entry = null;
  }

  String get _capsuleLabel {
    final s = _effective;
    final ch = s.upChannel;
    String vt;
    if (ch != 0) {
      vt = 'Raw';
    } else {
      final selected = s.effectiveVirtualTerminals.toList()..sort();
      if (selected.isEmpty) {
        vt = '全部';
      } else if (selected.length == 1) {
        vt = 'T${selected.first}';
      } else if (selected.length == 2) {
        vt = 'T${selected[0]},T${selected[1]}';
      } else {
        vt = '${selected.length} 终端';
      }
    }
    final halt = s.halted ? ' · Halt' : '';
    return 'Ch$ch · $vt$halt';
  }

  void _toggleVirtualTerminal(int terminalId) {
    final next = Set<int>.from(_effective.effectiveVirtualTerminals);
    if (!next.add(terminalId)) {
      next.remove(terminalId);
    }
    unawaited(
      _patchRuntime(
        RttRuntimePatch(
          setVirtualTerminals: true,
          virtualTerminals: next,
        ),
      ),
    );
  }

  Widget _buildFlyoutCard(BuildContext context) {
    final tokens = context.fluentTokens;
    final s = _effective;
    final channelMax = s.upChannelCount > 1 ? s.upChannelCount : 1;

    return DecoratedBox(
      key: ValueKey('rtt-flyout-${widget.session.id}'),
      decoration: BoxDecoration(
        color: tokens.bgElevated,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.surfaceStrokeFlyout),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. 控制块与后端摘要
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: tokens.bgSidebar,
                borderRadius: FluentRadius.mdBorder,
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.backendLabel,
                          overflow: TextOverflow.ellipsis,
                          style: fluentText(
                            size: FluentFontSizes.bodySm,
                            weight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        _connected ? '已连接' : '未连接',
                        style: fluentText(
                          size: FluentFontSizes.bodyXs,
                          weight: FontWeight.w500,
                          color: _connected
                              ? tokens.statusSuccess
                              : tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.controlBlockAddress,
                          overflow: TextOverflow.ellipsis,
                          style: fluentMono(
                            size: FluentFontSizes.bodyXs,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        '${s.upChannelCount}U / ${s.downChannelCount}D',
                        style: fluentMono(
                          size: FluentFontSizes.bodyXs,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 2. 通道切换
            Text(
              'RTT 通道',
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                weight: FontWeight.w600,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 4),
            FluentComboBox<int>(
              key: ValueKey('rtt-channel-select-${widget.session.id}'),
              value: s.upChannel.clamp(0, channelMax - 1),
              expand: true,
              height: 28,
              items: [
                for (var i = 0; i < channelMax; i++)
                  FluentComboItem<int>(
                    value: i,
                    label: i == 0 ? 'Ch0 · Terminal (含虚拟终端)' : 'Ch$i · 原始通道',
                  ),
              ],
              onChanged: _connected
                  ? (ch) => unawaited(
                      _patchRuntime(
                        RttRuntimePatch(upChannel: ch, downChannel: ch),
                      ),
                    )
                  : null,
            ),

            // 3. Channel 0 虚拟终端 4×4 过滤网格（支持单选/多选，再次点击取消）
            if (s.upChannel == 0) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final selectedTerminals = s.effectiveVirtualTerminals;
                  final isAll = selectedTerminals.isEmpty;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isAll
                                  ? '虚拟终端过滤 (Ch0)'
                                  : '虚拟终端过滤 (已选 ${selectedTerminals.length} 项)',
                              overflow: TextOverflow.ellipsis,
                              style: fluentText(
                                size: FluentFontSizes.bodyXs,
                                weight: FontWeight.w600,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _vtChip(
                            context,
                            key: ValueKey('rtt-vt-all-${widget.session.id}'),
                            label: '全部',
                            mono: false,
                            horizontalPadding: 10,
                            selected: isAll,
                            onTap: _connected && !isAll
                                ? () => unawaited(
                                    _patchRuntime(
                                      const RttRuntimePatch(
                                        setVirtualTerminals: true,
                                        virtualTerminals: {},
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (var row = 0; row < 4; row++) ...[
                        if (row > 0) const SizedBox(height: 4),
                        Row(
                          children: [
                            for (var col = 0; col < 4; col++) ...[
                              if (col > 0) const SizedBox(width: 4),
                              Expanded(
                                child: _vtChip(
                                  context,
                                  key: ValueKey(
                                    'rtt-vt-${row * 4 + col}-${widget.session.id}',
                                  ),
                                  label: 'T${row * 4 + col}',
                                  selected: selectedTerminals.contains(
                                    row * 4 + col,
                                  ),
                                  onTap: _connected
                                      ? () => _toggleVirtualTerminal(
                                          row * 4 + col,
                                        )
                                      : null,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],

            // 4. 目标芯片控制（Reset / Halt / 重扫 CB）
            const SizedBox(height: 10),
            Container(height: 1, color: tokens.borderSubtle),
            const SizedBox(height: 8),
            Text(
              '目标控制',
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                weight: FontWeight.w600,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: FluentButton(
                    size: FluentButtonSize.sm,
                    label: 'Reset',
                    onPressed: _connected && s.supportsTargetControl && !_busy
                        ? () => unawaited(
                            _patchRuntime(
                              const RttRuntimePatch(
                                action: RttRuntimeAction.reset,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FluentButton(
                    size: FluentButtonSize.sm,
                    label: s.halted ? 'Go' : 'Halt',
                    onPressed: _connected && s.supportsTargetControl && !_busy
                        ? () => unawaited(
                            _patchRuntime(
                              RttRuntimePatch(
                                action: s.halted
                                    ? RttRuntimeAction.go
                                    : RttRuntimeAction.halt,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FluentButton(
                    size: FluentButtonSize.sm,
                    label: '重扫 CB',
                    onPressed: _connected && !_busy
                        ? () => unawaited(
                            _patchRuntime(
                              const RttRuntimePatch(
                                action: RttRuntimeAction.rescanCb,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ],
            ),
            if (s.supportsServerShare) ...[
              const SizedBox(height: 8),
              FluentButton(
                size: FluentButtonSize.sm,
                variant: s.serverRunning
                    ? FluentButtonVariant.accent
                    : FluentButtonVariant.standard,
                label: s.serverRunning
                    ? '停止本地 RTT Server :${s.serverPort} (${s.serverClients})'
                    : '开启本地 RTT Server 共享 (:19021)',
                onPressed: _connected && !_busy
                    ? () => unawaited(
                        _patchRuntime(
                          RttRuntimePatch(
                            action: s.serverRunning
                                ? RttRuntimeAction.stopServer
                                : RttRuntimeAction.startServer,
                            serverPort: 19021,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vtChip(
    BuildContext context, {
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    bool mono = true,
    double horizontalPadding = 6,
  }) {
    final tokens = context.fluentTokens;
    return SizedBox(
      height: 24,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? tokens.accentSubtle : tokens.bgSidebar,
          borderRadius: FluentRadius.smBorder,
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.borderSubtle,
          ),
        ),
        child: FluentInteraction(
          key: key,
          semanticsButton: true,
          semanticsLabel: '虚拟终端 $label',
          borderRadius: FluentRadius.smBorder,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Center(
              child: Text(
                label,
                style: mono
                    ? fluentMono(
                        size: FluentFontSizes.bodyXs,
                        weight: selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      )
                    : fluentText(
                        size: FluentFontSizes.bodySm,
                        weight: selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final dotColor = !_connected
        ? tokens.textMuted
        : _effective.halted
        ? tokens.statusWarning
        : tokens.statusSuccess;

    return FluentTooltip(
      message: 'RTT 运行时控制（通道 / 虚拟终端 / Reset / Halt）',
      child: SizedBox(
        key: _anchorKey,
        height: 20,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.bgElevated,
            borderRadius: FluentRadius.smBorder,
            border: Border.all(color: tokens.borderDefault),
          ),
          child: FluentInteraction(
            key: ValueKey('session-rtt-flyout-${widget.session.id}'),
            semanticsButton: true,
            semanticsLabel: 'RTT 控制菜单 $_capsuleLabel',
            borderRadius: FluentRadius.smBorder,
            onTap: _toggleFlyout,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _capsuleLabel,
                    style: fluentMono(
                      size: FluentFontSizes.bodyXs,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    FluentAppIcons.chevronDown,
                    size: 11,
                    color: tokens.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
